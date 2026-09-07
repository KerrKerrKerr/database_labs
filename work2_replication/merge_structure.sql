-- ============================================================================
-- РАБОТА 2. ЗАДАНИЕ 2. СЛИЯНИЕ 3 ТЕСТОВЫХ БД В 1 ОБЩУЮ (merge replication).
--
-- 3 независимые БД (merge_src1, merge_src2, merge_src3), в каждой — таблица
-- products (id, product, price, city) + свой журнал изменений rep_changes.
-- В каждую тестовую БД можно добавлять/модифицировать/удалять данные.
-- Слияние происходит ТОЛЬКО при ручном запуске merge_agent.py:
--   все изменения из 3 БД переносятся в общую БД merge_common.
-- Разрешение конфликтов: «последний писавший выигрывает» по created_at.
-- ============================================================================

-- Таблица товаров (одинакова во всех 4 БД: 3 источника + общая)
CREATE TABLE IF NOT EXISTS products (
    id        INT PRIMARY KEY,
    product   VARCHAR(100) NOT NULL,
    price     NUMERIC(10,2) NOT NULL,
    city      VARCHAR(60)  NOT NULL,
    updated_at TIMESTAMP NOT NULL DEFAULT now()   -- для разрешения конфликтов
);

-- Журнал изменений (свой у каждого источника)
CREATE TABLE IF NOT EXISTS rep_changes (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    operation   VARCHAR(10) NOT NULL,   -- INSERT/UPDATE/DELETE
    row_id      INT,
    payload     JSONB NOT NULL,
    created_at  TIMESTAMP NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION fn_rep_log() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
BEGIN
    INSERT INTO rep_changes (operation, row_id, payload, created_at)
    VALUES (TG_OP, COALESCE(NEW.id, OLD.id),
            CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END, now());
    IF TG_OP = 'UPDATE' THEN RETURN NEW;
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_rep_products ON products;
CREATE TRIGGER trg_rep_products
    AFTER INSERT OR UPDATE OR DELETE ON products
    FOR EACH ROW EXECUTE FUNCTION fn_rep_log();

-- при UPDATE обновляем updated_at (нужно для разрешения конфликтов:
-- «последний писавший выигрывает»)
CREATE OR REPLACE FUNCTION fn_touch_updated() RETURNS TRIGGER
LANGUAGE plpgsql AS
$$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_touch_products ON products;
CREATE TRIGGER trg_touch_products
    BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION fn_touch_updated();
