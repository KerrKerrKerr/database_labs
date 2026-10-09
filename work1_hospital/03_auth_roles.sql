-- ============================================================================
-- РАБОТА 1. ЭТАП 3. СИСТЕМА АВТОРИЗАЦИИ: РОЛИ, ПОЛЬЗОВАТЕЛИ, ПРАВА ДОСТУПА
--
-- Логические роли (группы, NOLOGIN):
--   admin_role   - администраторы: все таблицы, все права
--   doctor_role  - врачи: только свои пациенты (RLS), без таблиц аудита
--   patient_role - пациенты: только свои данные (медкарта)
--   guest_role   - гости: только справочная информация о врачах и расписании
--
-- Логин-пользователи (LOGIN) получают права через членство в группе.
-- Связь «логин -> запись БД» хранится в таблице users (doctor_id/patient_id)
-- и используется RLS-политиками через функции get_my_doctor_id()/
-- get_my_patient_id() (SECURITY INVOKER, current_user — см. ниже).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- ГРУППОВЫЕ РОЛИ
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='admin_role')   THEN CREATE ROLE admin_role   NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='doctor_role')  THEN CREATE ROLE doctor_role  NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='patient_role') THEN CREATE ROLE patient_role NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='guest_role')   THEN CREATE ROLE guest_role   NOLOGIN; END IF;
END $$;

-- ----------------------------------------------------------------------------
-- ФУНКЦИИ ОПРЕДЕЛЕНИЯ «СВОИХ» ЗАПИСЕЙ
-- SECURITY INVOKER + current_user (патч 2026-09-18):
--   * current_user меняется при SET ROLE -> «взять роль врача/пациента» в psql
--     работает корректно (ранее: SECURITY DEFINER + session_user, а session_user
--     SET ROLE не меняет -> 0 строк);
--   * при прямом логине (psql, web-backend) current_user = session_user = логин,
--     поведение не меняется;
--   * INVOKER читает users от имени вызывающего -> ролям нужен SELECT на users.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION get_my_doctor_id() RETURNS INT
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = public AS
$$
    SELECT u.doctor_id FROM public.users u
    WHERE u.username = current_user AND u.role = 'doctor' AND u.active = 1;
$$;

CREATE OR REPLACE FUNCTION get_my_patient_id() RETURNS INT
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = public AS
$$
    SELECT u.patient_id FROM public.users u
    WHERE u.username = current_user AND u.role = 'patient' AND u.active = 1;
$$;

-- get_my_*_id() выполняется SECURITY INVOKER и читает users от имени вызывающего:
GRANT SELECT ON users TO doctor_role, patient_role;

-- ----------------------------------------------------------------------------
-- ПОЛЬЗОВАТЕЛИ (LOGIN). Пароли соответствуют таблице users.
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='admin')        THEN CREATE ROLE admin        LOGIN PASSWORD 'Admin2026!';      END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='dr_smirnov')   THEN CREATE ROLE dr_smirnov   LOGIN PASSWORD 'DrSmirnov2026!';  END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='dr_ivanova')   THEN CREATE ROLE dr_ivanova   LOGIN PASSWORD 'DrIvanova2026!';  END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='dr_kuznetsov') THEN CREATE ROLE dr_kuznetsov LOGIN PASSWORD 'DrKuznetsov2026!';END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='p_ivanov')     THEN CREATE ROLE p_ivanov     LOGIN PASSWORD 'Patient2026!';    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='p_sidorova')   THEN CREATE ROLE p_sidorova   LOGIN PASSWORD 'Patient2026!';    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='guest')        THEN CREATE ROLE guest        LOGIN PASSWORD 'Guest2026!';      END IF;
END $$;

GRANT admin_role   TO admin;
GRANT doctor_role  TO dr_smirnov, dr_ivanova, dr_kuznetsov;
-- BYPASSRLS задаётся на логин-роли (через членство в группе НЕ наследуется):
-- администратор видит/меняет все записи, включая RLS-таблицы
ALTER ROLE admin BYPASSRLS;
GRANT patient_role TO p_ivanov, p_sidorova;
GRANT guest_role   TO guest;

-- ----------------------------------------------------------------------------
-- СХЕМА: доступ
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO admin_role, doctor_role, patient_role, guest_role;
-- SELECT на секвенции нужен pg_dump (администратор делает резервные копии)
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO admin_role, doctor_role, patient_role, guest_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO admin_role, doctor_role, patient_role, guest_role;

-- ----------------------------------------------------------------------------
-- АДМИНИСТРАТОР: всё
-- ----------------------------------------------------------------------------
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO admin_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL PRIVILEGES ON TABLES TO admin_role;

-- ----------------------------------------------------------------------------
-- ГОСТЬ: только справочное о врачах, отделениях, палатах, расписании
-- ----------------------------------------------------------------------------
GRANT SELECT ON departments, specializations, doctors, rooms, work_schedule TO guest_role;

-- ----------------------------------------------------------------------------
-- ВРАЧ: справочники + свои пациенты (ограничение через RLS)
-- ----------------------------------------------------------------------------
GRANT SELECT ON departments, specializations, doctors, diseases, rooms, work_schedule TO doctor_role;
GRANT SELECT, INSERT, UPDATE ON patients, patient_diagnoses, patient_stays TO doctor_role;
-- таблицы аудита врачу НЕ выдаём (SELECT не грантится)

-- ----------------------------------------------------------------------------
-- ПАЦИЕНТ: свои данные + свой лечащий врач; СВОЮ запись patients может править
-- ----------------------------------------------------------------------------
GRANT SELECT ON patient_diagnoses, patient_stays, doctors, work_schedule TO patient_role;
GRANT SELECT, UPDATE ON patients TO patient_role;

-- ----------------------------------------------------------------------------
-- ROW LEVEL SECURITY
-- ----------------------------------------------------------------------------
ALTER TABLE patients         ENABLE ROW LEVEL SECURITY;
ALTER TABLE patient_diagnoses ENABLE ROW LEVEL SECURITY;
ALTER TABLE patient_stays    ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_schedule    ENABLE ROW LEVEL SECURITY;
-- администраторам RLS не применять (bypass)
ALTER TABLE patients         FORCE  ROW LEVEL SECURITY;
ALTER TABLE patient_diagnoses FORCE  ROW LEVEL SECURITY;
ALTER TABLE patient_stays    FORCE  ROW LEVEL SECURITY;
ALTER TABLE work_schedule    FORCE  ROW LEVEL SECURITY;
ALTER ROLE admin_role BYPASSRLS;

-- ПАЦИЕНТЫ: видит только себя
DROP POLICY IF EXISTS patients_own ON patients;
CREATE POLICY patients_own ON patients FOR SELECT TO patient_role
    USING (id = get_my_patient_id());
-- и может ПРАВИТЬ ТОЛЬКО СВОЮ запись (USING/WITH CHECK id = свой id:
-- чужие строки не видны, а id (identity) переписать на чужой нельзя)
DROP POLICY IF EXISTS patients_self_upd ON patients;
CREATE POLICY patients_self_upd ON patients FOR UPDATE TO patient_role
    USING (id = get_my_patient_id())
    WITH CHECK (id = get_my_patient_id());

-- ВРАЧИ: видят только своих пациентов (запись — UPDATE/INSERT, см. 07_rls_write_access.sql)
DROP POLICY IF EXISTS patients_doctor ON patients;
CREATE POLICY patients_doctor ON patients FOR SELECT TO doctor_role
    USING (doctor_id = get_my_doctor_id());

-- МЕДКАРТЫ (diagnoses): пациент — свои; врач — по своим пациентам
DROP POLICY IF EXISTS diag_own ON patient_diagnoses;
CREATE POLICY diag_own ON patient_diagnoses FOR SELECT TO patient_role
    USING (patient_id = get_my_patient_id());
DROP POLICY IF EXISTS diag_doctor ON patient_diagnoses;
CREATE POLICY diag_doctor ON patient_diagnoses FOR SELECT TO doctor_role
    USING (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));

-- ГОСПИТАЛИЗАЦИИ: пациент — свои; врач — по своим пациентам
DROP POLICY IF EXISTS stays_own ON patient_stays;
CREATE POLICY stays_own ON patient_stays FOR SELECT TO patient_role
    USING (patient_id = get_my_patient_id());
DROP POLICY IF EXISTS stays_doctor ON patient_stays;
CREATE POLICY stays_doctor ON patient_stays FOR SELECT TO doctor_role
    USING (patient_id IN (SELECT id FROM patients WHERE doctor_id = get_my_doctor_id()));

-- РАСПИСАНИЕ: врач — своё; пациент и гость — общее (чтобы знать, когда прийти)
DROP POLICY IF EXISTS sched_own ON work_schedule;
CREATE POLICY sched_own ON work_schedule FOR SELECT TO doctor_role
    USING (doctor_id = get_my_doctor_id());
DROP POLICY IF EXISTS sched_public ON work_schedule;
CREATE POLICY sched_public ON work_schedule FOR SELECT TO patient_role, guest_role
    USING (true);
