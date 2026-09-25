-- ============================================================================
-- РАБОТА 1. P.S. УДАЛЕНИЕ ДАННЫХ БЕЗ DELETE (SOFT DELETE)
--
-- Правило: информацию из БД не удалять. Столбец active:
--   1 - запись активна,  0 - запись «удалена».
-- Инструкция DELETE запрещена триггером на всех бизнес-таблицах.
-- Удаление — процедура pr_soft_delete('table', id);
-- Восстановление — процедура pr_restore('table', id).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Триггер-защита: прямой DELETE запрещён
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_no_hard_delete() RETURNS TRIGGER
LANGUAGE plpgsql AS
$$
BEGIN
    RAISE EXCEPTION 'Прямое удаление (DELETE) запрещено: используйте процедуру pr_soft_delete(«таблица», id)';
END;
$$;

CREATE TRIGGER trg_no_delete_doctors        BEFORE DELETE ON doctors         FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_staff          BEFORE DELETE ON staff           FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_patients       BEFORE DELETE ON patients        FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_diagnoses      BEFORE DELETE ON patient_diagnoses FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_rooms          BEFORE DELETE ON rooms           FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_stays          BEFORE DELETE ON patient_stays   FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_schedule       BEFORE DELETE ON work_schedule   FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_departments    BEFORE DELETE ON departments     FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_specializations BEFORE DELETE ON specializations FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_diseases       BEFORE DELETE ON diseases        FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();
CREATE TRIGGER trg_no_delete_users          BEFORE DELETE ON users           FOR EACH ROW EXECUTE FUNCTION trg_no_hard_delete();

-- ----------------------------------------------------------------------------
-- pr_soft_delete — «удаление» записи (active := 0)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_soft_delete(p_table TEXT, p_id INT)
LANGUAGE plpgsql SECURITY INVOKER AS
$$
DECLARE
    v_ok BOOLEAN;
BEGIN
    -- защита от подстановки чужого имени таблицы
    IF p_table NOT IN ('doctors','staff','patients','patient_diagnoses','rooms',
                       'patient_stays','work_schedule','departments','specializations',
                       'diseases','users') THEN
        RAISE EXCEPTION 'Таблица "%" не поддерживает soft delete', p_table;
    END IF;

    EXECUTE format('UPDATE %I SET active = 0 WHERE id = $1 AND active = 1', p_table)
    USING p_id;
    GET DIAGNOSTICS v_ok = ROW_COUNT;

    IF NOT v_ok THEN
        RAISE EXCEPTION 'Запись %.% не найдена или уже удалена', p_table, p_id;
    END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- pr_restore — восстановление «удалённой» записи (active := 1)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_restore(p_table TEXT, p_id INT)
LANGUAGE plpgsql SECURITY INVOKER AS
$$
DECLARE
    v_ok BOOLEAN;
BEGIN
    IF p_table NOT IN ('doctors','staff','patients','patient_diagnoses','rooms',
                       'patient_stays','work_schedule','departments','specializations',
                       'diseases','users') THEN
        RAISE EXCEPTION 'Таблица "%" не поддерживает восстановление', p_table;
    END IF;

    EXECUTE format('UPDATE %I SET active = 1 WHERE id = $1 AND active = 0', p_table)
    USING p_id;
    GET DIAGNOSTICS v_ok = ROW_COUNT;

    IF NOT v_ok THEN
        RAISE EXCEPTION 'Запись %.% не найдена или уже активна', p_table, p_id;
    END IF;
END;
$$;

-- Администраторы имеют доступ к процедурам
GRANT EXECUTE ON PROCEDURE pr_soft_delete(TEXT, INT) TO admin_role;
GRANT EXECUTE ON PROCEDURE pr_restore(TEXT, INT)     TO admin_role;
