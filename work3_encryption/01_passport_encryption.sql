-- ============================================================================
-- РАБОТА 3. ШИФРОВАНИЕ ДАННЫХ (PostgreSQL)
-- 1) Столбец patients.passport_number — шифруется AES-256 (pgcrypto)
--    при записи; в столбце лежит только base64-цифротекст.
-- 2) Ключ — в таблице enc_keys (32 байта = AES-256), читает только postgres/admin.
-- Пароли пользователей уже шифруются (bcrypt, pgcrypto) — см. Работу 1.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Таблица ключей шифрования
CREATE TABLE IF NOT EXISTS enc_keys (
    name      TEXT PRIMARY KEY,
    key_data  BYTEA NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
REVOKE ALL ON enc_keys FROM PUBLIC, admin_role, doctor_role, patient_role, guest_role;
GRANT SELECT ON enc_keys TO admin;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM enc_keys WHERE name = 'passport_aes256') THEN
        INSERT INTO enc_keys (name, key_data)
        VALUES ('passport_aes256', gen_random_bytes(32));
    END IF;
END $$;

-- Столбец с зашифрованным паспортом
ALTER TABLE patients ADD COLUMN IF NOT EXISTS passport_number TEXT;
COMMENT ON COLUMN patients.passport_number IS
    'Номер паспорта в зашифрованном виде (AES-256, base64); открытым текстом — через fn_decrypt_passport()';

-- Шифрование: открытое значение -> base64-цифротекст
CREATE OR REPLACE FUNCTION fn_encrypt_passport(v TEXT) RETURNS TEXT
LANGUAGE sql STABLE AS $$
    SELECT encode(
        encrypt(convert_to(nullif(btrim(v), ''), 'UTF8'),
                (SELECT key_data FROM enc_keys WHERE name = 'passport_aes256'),
                'aes'),
        'base64');
$$;
REVOKE EXECUTE ON FUNCTION fn_encrypt_passport(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION fn_encrypt_passport(TEXT) TO postgres, admin;

-- Расшифрование: base64-цифротекст -> открытое значение
CREATE OR REPLACE FUNCTION fn_decrypt_passport(v TEXT) RETURNS TEXT
LANGUAGE sql STABLE AS $$
    SELECT NULLIF(convert_from(
        decrypt(decode(nullif(btrim(v), ''), 'base64'),
                (SELECT key_data FROM enc_keys WHERE name = 'passport_aes256'),
                'aes'),
        'UTF8'), '');
$$;
REVOKE EXECUTE ON FUNCTION fn_decrypt_passport(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION fn_decrypt_passport(TEXT) TO postgres, admin;

-- Удобные процедуры для работы с паспортом пациента
CREATE OR REPLACE PROCEDURE pr_set_passport(p_patient_id INT, p_passport TEXT)
LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
    UPDATE patients SET passport_number = fn_encrypt_passport(p_passport)
    WHERE id = p_patient_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Пациент id=% не найден', p_patient_id;
    END IF;
END;
$$;
REVOKE EXECUTE ON PROCEDURE pr_set_passport(INT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE pr_set_passport(INT, TEXT) TO admin, doctor_role;

CREATE OR REPLACE FUNCTION fn_get_passport(p_patient_id INT) RETURNS TEXT
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
BEGIN
    RETURN fn_decrypt_passport(
        (SELECT passport_number FROM patients WHERE id = p_patient_id));
END $$;
REVOKE EXECUTE ON FUNCTION fn_get_passport(INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION fn_get_passport(INT) TO admin;

-- Страховка: если в столбец попало открытое 10-значное значение — зашифровать
CREATE OR REPLACE FUNCTION trg_passport_encrypt() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.passport_number IS DISTINCT FROM OLD.passport_number
       AND NEW.passport_number ~ '^[0-9]{10}$' THEN
        NEW.passport_number := fn_encrypt_passport(NEW.passport_number);
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_passport_encrypt ON patients;
CREATE TRIGGER trg_passport_encrypt
    BEFORE INSERT OR UPDATE OF passport_number ON patients
    FOR EACH ROW EXECUTE FUNCTION trg_passport_encrypt();

-- ============================================================================
-- Данные: паспорта 15 пациентам (запись открытым текстом — триггер зашифрует)
-- ============================================================================
UPDATE patients
SET passport_number = lpad((1000000000 + id * 7331159)::text, 10, '0')
WHERE passport_number IS NULL;

-- Пересчитываем секвенцию (явные id)
SELECT setval(pg_get_serial_sequence('patients', 'id'), (SELECT max(id) FROM patients));

-- Проверка: в столбце — только base64-цифротекст
SELECT id, last_name, passport_number AS В_СТОЛБЦЕ_шифр
FROM patients ORDER BY id
LIMIT 5;
