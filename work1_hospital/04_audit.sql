-- ============================================================================
-- РАБОТА 1. ЭТАП 3 (продолжение). ТАБЛИЦЫ АУДИТА И ФКСАЦИЯ ДЕЙСТВИЙ
--
-- В audit_log фиксируются:
--   * INSERT / UPDATE / DELETE  во всех бизнес-таблицах (триггеры);
--   * CONNECT / DISCONNECT — подключение пользователя к БД;
--   * время каждого действия (created_at), IP, старые и новые данные (JSONB).
-- Доступ к audit_log — только у администратора (права в 03_auth_roles.sql).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Функция-триггер аудита DML
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_audit() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
BEGIN
    INSERT INTO audit_log (user_name, action, table_name, record_id, old_data, new_data, ip_address, created_at)
    VALUES (
        session_user,
        TG_OP,
        TG_TABLE_NAME,
        COALESCE(NEW.id, OLD.id),
        CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
        CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END,
        inet_client_addr(),
        now()
    );
    IF TG_OP = 'UPDATE' THEN
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

-- Триггеры на всех бизнес-таблицах
CREATE TRIGGER trg_audit_doctors       AFTER INSERT OR UPDATE OR DELETE ON doctors         FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_staff         AFTER INSERT OR UPDATE OR DELETE ON staff           FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_patients      AFTER INSERT OR UPDATE OR DELETE ON patients        FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_diagnoses     AFTER INSERT OR UPDATE OR DELETE ON patient_diagnoses FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_rooms         AFTER INSERT OR UPDATE OR DELETE ON rooms           FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_stays         AFTER INSERT OR UPDATE OR DELETE ON patient_stays   FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_schedule      AFTER INSERT OR UPDATE OR DELETE ON work_schedule   FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_departments   AFTER INSERT OR UPDATE OR DELETE ON departments     FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_diseases      AFTER INSERT OR UPDATE OR DELETE ON diseases        FOR EACH ROW EXECUTE FUNCTION fn_audit();
CREATE TRIGGER trg_audit_users         AFTER INSERT OR UPDATE OR DELETE ON users           FOR EACH ROW EXECUTE FUNCTION fn_audit();

-- ----------------------------------------------------------------------------
-- АУДИТ СОЕДИНЕНИЙ
-- ----------------------------------------------------------------------------
-- fn_capture_sessions: вызывается раз в минуту планировщиком pg_cron.
-- Находит новые сессии из pg_stat_activity и пишет в audit_log 'CONNECT'.
CREATE OR REPLACE FUNCTION fn_capture_sessions() RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
DECLARE n INT;
BEGIN
    -- фиксируем ТОЛЬКО новые сессии (RETURNING), старые не дублируем
    WITH new_sessions AS (
        INSERT INTO audit_sessions (pid, user_name, client_addr, connected_at)
        SELECT s.pid, s.usename, s.client_addr, s.backend_start
        FROM pg_stat_activity s
        WHERE s.datname = current_database()
          AND s.usename IS NOT NULL
          AND s.usename NOT IN ('postgres', 'pg_cron')
        ON CONFLICT (pid) DO NOTHING
        RETURNING pid, user_name, client_addr, connected_at
    )
    INSERT INTO audit_log (user_name, action, table_name, ip_address, created_at)
    SELECT user_name, 'CONNECT', 'session', client_addr, connected_at
    FROM new_sessions;

    GET DIAGNOSTICS n = ROW_COUNT;

    -- чистим сессии, которые уже разорвались (pid больше не в pg_stat_activity)
    DELETE FROM audit_sessions a
    WHERE NOT EXISTS (SELECT 1 FROM pg_stat_activity s WHERE s.pid = a.pid);
    RETURN n;
END;
$$;

-- fn_log_disconnection: вызывается при выходе (приложением) по pid сессии
CREATE OR REPLACE FUNCTION fn_log_disconnection(p_pid INT) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
DECLARE
    v_user VARCHAR(100);
    v_addr INET;
BEGIN
    DELETE FROM audit_sessions WHERE pid = p_pid
    RETURNING user_name, client_addr INTO v_user, v_addr;
    IF v_user IS NOT NULL THEN
        INSERT INTO audit_log (user_name, action, table_name, ip_address, created_at)
        VALUES (v_user, 'DISCONNECT', 'session', inet_client_addr(), now());
        RETURN 1;
    END IF;
    RETURN 0;
END;
$$;

-- Раз в минуту — фиксация новых подключений
SELECT cron.schedule('audit-capture-sessions', '*/1 * * * *', 'SELECT fn_capture_sessions();');

-- Администратор должен иметь доступ к схеме pg_cron (нужен для pg_dump)
GRANT USAGE ON SCHEMA cron TO admin_role;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA cron TO admin_role;
