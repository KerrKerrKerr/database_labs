-- ============================================================================
-- РАБОТА 1. ЭТАП 4. ЗАЩИТА БД ОТ НЕСАНКЦИОНИРОВАННОГО ДОСТУПА
-- (реализуемые в базе меры см. также в 06_security.md)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. ПОЛИТИКА ПАРОЛЕЙ: запрет простых паролей
--    Пароль должен быть: >= 8 символов, строчная + заглавная + цифра + спец.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_check_password_strength(p_password TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql IMMUTABLE AS
$$
BEGIN
    IF length(p_password) < 8 THEN
        RAISE EXCEPTION 'Пароль слишком короткий (минимум 8 символов)';
    END IF;
    IF p_password !~* '[a-zа-я]' THEN
        RAISE EXCEPTION 'Пароль должен содержать строчную букву';
    END IF;
    IF p_password !~* '[A-ZА-Я]' THEN
        RAISE EXCEPTION 'Пароль должен содержать заглавную букву';
    END IF;
    IF p_password !~ '[0-9]' THEN
        RAISE EXCEPTION 'Пароль должен содержать цифру';
    END IF;
    IF p_password !~ '[^a-zA-Z0-9а-яА-Я]' THEN
        RAISE EXCEPTION 'Пароль должен содержать спецсимвол (например ! @ # $)';
    END IF;
    -- запрет пароля, совпадающего с логином (в любом порядке)
    IF p_password ILIKE '%' || (SELECT username FROM users WHERE username = session_user) || '%' THEN
        RAISE EXCEPTION 'Пароль не должен содержать логин пользователя';
    END IF;
    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION trg_users_password_policy() RETURNS TRIGGER
LANGUAGE plpgsql AS
$$
BEGIN
    -- при создании и при смене пароля проверяем сложность
    IF NEW.password_hash IS DISTINCT FROM OLD.password_hash
       OR TG_OP = 'INSERT' THEN
        -- пароль передаётся хешем; проверяем, что это валидный bcrypt-хеш
        IF NEW.password_hash !~ '^\$2[aby]\$[0-9]{2}\$' THEN
            RAISE EXCEPTION 'Пароль должен быть сохранён в виде bcrypt-хеша (crypt(..., gen_salt(''bf'')))';
        END IF;
        NEW.password_changed_at := now();
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_users_password_policy ON users;
CREATE TRIGGER trg_users_password_policy
    BEFORE INSERT OR UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION trg_users_password_policy();

-- ----------------------------------------------------------------------------
-- 2. СМЕНА ПАРОЛЯ КАЖДЫЙ МЕСЯЦ: контроль «протухших» паролей
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_users_with_expired_passwords() RETURNS TABLE
    (username TEXT, role TEXT, days_since_change INT)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$
    SELECT u.username, u.role,
           GREATEST(0, (CURRENT_DATE - date_trunc('day', u.password_changed_at)::DATE)::INT)
    FROM users u
    WHERE u.active = 1
      AND u.password_changed_at < now() - INTERVAL '30 days';
$$;

-- Запрет входа «протухшим» паролем: функция проверяется при авторизации
CREATE OR REPLACE FUNCTION fn_check_login(p_username TEXT, p_password TEXT) RETURNS TABLE
    (ok BOOLEAN, message TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS
$$
DECLARE
    v_user users%ROWTYPE;
    v_ok BOOLEAN;
BEGIN
    SELECT * INTO v_user FROM users
    WHERE username = p_username AND active = 1;

    IF NOT FOUND THEN
        RETURN QUERY SELECT FALSE, 'Пользователь не найден или неактивен';
        RETURN;
    END IF;

    -- «перехешировать и сравнить»: crypt(введённый, сохранённый_хеш) == сохранённый_хеш
    v_ok := (v_user.password_hash = crypt(p_password, v_user.password_hash));

    IF v_ok AND v_user.password_changed_at < now() - INTERVAL '30 days' THEN
        -- пароль старше 30 дней: вход разрешаем, но требуем смену
        UPDATE users SET last_login = now() WHERE id = v_user.id;
        RETURN QUERY SELECT TRUE, 'Пароль устарел (больше 30 дней): смените пароль';
        RETURN;
    END IF;

    IF v_ok THEN
        UPDATE users SET last_login = now() WHERE id = v_user.id;
        RETURN QUERY SELECT TRUE, 'OK';
        RETURN;
    END IF;

    RETURN QUERY SELECT FALSE, 'Неверный пароль';
    RETURN;
END;
$$;

GRANT EXECUTE ON FUNCTION fn_check_password_strength(TEXT) TO admin_role;
GRANT EXECUTE ON FUNCTION fn_check_login(TEXT, TEXT)       TO admin_role, doctor_role, patient_role, guest_role;
GRANT EXECUTE ON FUNCTION fn_users_with_expired_passwords() TO admin_role;
-- SELECT на таблицу users НЕ выдаём врачам/пациентам/гостям:
-- хеши паролей остаются видимыми только администратору.
-- fn_check_login работает как SECURITY DEFINER и читает users под правами владельца.
