-- ============================================================================
-- РАБОТА 2. ЗАДАНИЕ 1. РЕПЛИКАЦИЯ ТРАНЗАКЦИЙ (PostgreSQL)
--
-- Аналог transactional replication из MS SQL, перенесённый на PostgreSQL:
--   * основная БД hospital  — куда вносят изменения (INSERT/UPDATE/DELETE);
--   * 2 подписчика на том же сервере: hospital_sub1, hospital_sub2;
--   * «агент репликации» переносит транзакции (изменения) из журнала
--     rep_changes основной БД в БД подписчиков.
--
-- Механика:
--   1) триггеры на бизнес-таблицах основной БД пишут каждое изменение
--      в журнал rep_changes (таблица, операция, id строки, полные данные JSONB);
--   2) агент (replication_agent.py) забирает НЕ применённые (applied=false)
--      записи журнала, применяет их в каждой БД подписчика (upsert/delete)
--      и помечает применёнными.
--   Вариант 1: агент запускается вручную  (run_replication.sh)
--   Вариант 2: агент запускается по расписанию каждые 3 минуты (install_cron.sh)
-- ============================================================================

-- Журнал изменений (аналог distribution database)
CREATE TABLE IF NOT EXISTS rep_changes (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name  VARCHAR(100) NOT NULL,
    operation   VARCHAR(10)  NOT NULL,          -- INSERT / UPDATE / DELETE
    row_id      INT,
    payload     JSONB NOT NULL,                 -- полные данные строки (NEW или OLD)
    created_at  TIMESTAMP NOT NULL DEFAULT now(),
    applied     BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE INDEX IF NOT EXISTS idx_rep_pending ON rep_changes(applied, id) WHERE NOT applied;

-- Триггер: логирование изменений
CREATE OR REPLACE FUNCTION fn_rep_log() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
BEGIN
    INSERT INTO rep_changes (table_name, operation, row_id, payload)
    VALUES (
        TG_TABLE_NAME,
        TG_OP,
        COALESCE(NEW.id, OLD.id),
        CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END
    );
    IF TG_OP = 'UPDATE' THEN RETURN NEW;
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

-- Триггеры на всех бизнес-таблицах (таблицы аудита и сам журнал — исключены)
DO $$
DECLARE t TEXT;
BEGIN
    FOREACH t IN ARRAY ARRAY['departments','specializations','doctors','staff',
                             'patients','diseases','patient_diagnoses','rooms',
                             'patient_stays','work_schedule','users']
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_rep_%I ON %I', t, t);
        EXECUTE format(
            'CREATE TRIGGER trg_rep_%I AFTER INSERT OR UPDATE OR DELETE ON %I
             FOR EACH ROW EXECUTE FUNCTION fn_rep_log()', t, t);
    END LOOP;
END $$;
