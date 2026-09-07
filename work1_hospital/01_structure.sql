-- ============================================================================
-- РАБОТА 1. БАЗА ДАННЫХ «БОЛЬНИЦА» — ЭТАП 1. СТРУКТУРА
-- PostgreSQL 16
--
-- Словарь таблиц:
--   departments       - отделения больницы
--   specializations   - врачебные специальности
--   doctors           - врачи
--   staff             - другой персонал (медсестры, санитары, лаборанты)
--   patients          - пациенты (личные данные + лечащий врач)
--   diseases          - справочник заболеваний (коды МКБ)
--   patient_diagnoses - заболевания пациентов (медицинские карты)
--   rooms             - палаты
--   patient_stays     - госпитализация пациентов в палаты
--   work_schedule     - расписание работы врачей (смены)
--   users             - пользователи системы (авторизация, см. 03_auth_roles.sql)
--   audit_log         - журнал аудита (см. 04_audit.sql)
--
-- ПРАВИЛО «ДАННЫЕ НЕ УДАЛЯЮТСЯ»:
--   Во всех бизнес-таблицах есть столбец active:
--     1 - запись активна,  0 - запись «удалена» (soft delete).
--   Прямая инструкция DELETE запрещена триггером (см. 05_soft_delete.sql),
--   удаление выполняется процедурой pr_soft_delete().
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;   -- хеширование паролей (bcrypt)
-- pg_cron создаётся только в «основной» БД (cron.database_name);
-- подписчики репликации (Работа 2) получают структуру без него
DO $$
BEGIN
    IF current_database() = current_setting('cron.database_name', true) THEN
        CREATE EXTENSION IF NOT EXISTS pg_cron;
    END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 1. Отделения
-- ----------------------------------------------------------------------------
CREATE TABLE departments (
    id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name     VARCHAR(100) NOT NULL,
    active   SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- ----------------------------------------------------------------------------
-- 2. Врачебные специальности
-- ----------------------------------------------------------------------------
CREATE TABLE specializations (
    id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name     VARCHAR(100) NOT NULL,
    active   SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- ----------------------------------------------------------------------------
-- 3. Врачи
-- ----------------------------------------------------------------------------
CREATE TABLE doctors (
    id            INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name    VARCHAR(50)  NOT NULL,
    last_name     VARCHAR(50)  NOT NULL,
    middle_name   VARCHAR(50),
    spec_id       INT REFERENCES specializations(id),
    department_id INT REFERENCES departments(id),
    phone         VARCHAR(20),
    email         VARCHAR(100),
    hire_date     DATE NOT NULL DEFAULT CURRENT_DATE,
    salary        NUMERIC(10,2),
    active        SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_doctors_spec ON doctors(spec_id);
CREATE INDEX idx_doctors_dept ON doctors(department_id);

-- ----------------------------------------------------------------------------
-- 4. Другой персонал больницы
-- ----------------------------------------------------------------------------
CREATE TABLE staff (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name      VARCHAR(50) NOT NULL,
    last_name       VARCHAR(50) NOT NULL,
    middle_name     VARCHAR(50),
    position        VARCHAR(100) NOT NULL,   -- медсестра, санитар, лаборант...
    department_id   INT REFERENCES departments(id),
    phone           VARCHAR(20),
    hire_date       DATE NOT NULL DEFAULT CURRENT_DATE,
    salary          NUMERIC(10,2),
    active          SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_staff_dept ON staff(department_id);

-- ----------------------------------------------------------------------------
-- 5. Пациенты (личные данные; doctor_id - лечащий врач)
-- ----------------------------------------------------------------------------
CREATE TABLE patients (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name      VARCHAR(50)  NOT NULL,
    last_name       VARCHAR(50)  NOT NULL,
    middle_name     VARCHAR(50),
    birth_date      DATE NOT NULL,
    phone           VARCHAR(20),
    email           VARCHAR(100),
    insurance       VARCHAR(100),                -- полис ОМС/ДМС
    doctor_id       INT REFERENCES doctors(id),  -- лечащий врач
    active          SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_patients_doctor ON patients(doctor_id);

-- ----------------------------------------------------------------------------
-- 6. Справочник заболеваний
-- ----------------------------------------------------------------------------
CREATE TABLE diseases (
    id         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    icd_code   VARCHAR(10)  NOT NULL,            -- код МКБ-10
    name       VARCHAR(200) NOT NULL,
    active     SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- ----------------------------------------------------------------------------
-- 7. Заболевания пациентов (медицинские карты)
-- ----------------------------------------------------------------------------
CREATE TABLE patient_diagnoses (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id      INT NOT NULL REFERENCES patients(id),
    disease_id      INT NOT NULL REFERENCES diseases(id),
    doctor_id       INT REFERENCES doctors(id),   -- врач, поставивший диагноз
    diagnosis_date  DATE NOT NULL DEFAULT CURRENT_DATE,
    notes           TEXT,
    active          SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_diag_patient ON patient_diagnoses(patient_id);
CREATE INDEX idx_diag_doctor  ON patient_diagnoses(doctor_id);

-- ----------------------------------------------------------------------------
-- 8. Палаты
-- ----------------------------------------------------------------------------
CREATE TABLE rooms (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_number     VARCHAR(10) NOT NULL,
    floor           SMALLINT NOT NULL,
    room_type       VARCHAR(50) NOT NULL,        -- общие, палата для двоих, реанимация...
    capacity        SMALLINT NOT NULL,
    price_per_day   NUMERIC(10,2) NOT NULL DEFAULT 0,
    active          SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- ----------------------------------------------------------------------------
-- 9. Госпитализация пациентов в палаты
-- ----------------------------------------------------------------------------
CREATE TABLE patient_stays (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id      INT NOT NULL REFERENCES patients(id),
    room_id         INT NOT NULL REFERENCES rooms(id),
    bed_number      SMALLINT NOT NULL,
    admit_date      DATE NOT NULL DEFAULT CURRENT_DATE,
    discharge_date  DATE,
    active          SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_stays_patient ON patient_stays(patient_id);
CREATE INDEX idx_stays_room    ON patient_stays(room_id);

-- ----------------------------------------------------------------------------
-- 10. Расписание работы врачей (смены: поликлиника / стационар / дежурство)
-- ----------------------------------------------------------------------------
CREATE TABLE work_schedule (
    id           INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    doctor_id    INT NOT NULL REFERENCES doctors(id),
    work_date    DATE NOT NULL,
    shift_start  TIME NOT NULL DEFAULT '08:00',
    shift_end    TIME NOT NULL DEFAULT '20:00',
    duty_type    VARCHAR(50) NOT NULL DEFAULT 'ambulance',  -- ambulance/station/duty
    active       SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_schedule_doctor ON work_schedule(doctor_id);
CREATE INDEX idx_schedule_date   ON work_schedule(work_date);

-- ----------------------------------------------------------------------------
-- 11. Пользователи системы (авторизация; роли и права - 03_auth_roles.sql)
--     role: admin / doctor / patient / guest
--     doctor_id / patient_id связывают логин с записью в БД
-- ----------------------------------------------------------------------------
CREATE TABLE users (
    id                   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username             VARCHAR(50)  NOT NULL UNIQUE,
    password_hash        VARCHAR(200) NOT NULL,   -- bcrypt-хеш (pgcrypto)
    role                 VARCHAR(20)  NOT NULL CHECK (role IN ('admin','doctor','patient','guest')),
    doctor_id            INT REFERENCES doctors(id),
    patient_id           INT REFERENCES patients(id),
    last_login           TIMESTAMP,
    password_changed_at  TIMESTAMP NOT NULL DEFAULT now(),
    active               SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);
CREATE INDEX idx_users_doctor  ON users(doctor_id);
CREATE INDEX idx_users_patient ON users(patient_id);

-- ----------------------------------------------------------------------------
-- 12. Журнал аудита (заполняется триггерами, см. 04_audit.sql)
--     action: INSERT / UPDATE / DELETE / CONNECT / DISCONNECT
-- ----------------------------------------------------------------------------
CREATE TABLE audit_log (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_name   VARCHAR(100),
    action      VARCHAR(20) NOT NULL,
    table_name  VARCHAR(100),
    record_id   INT,
    old_data    JSONB,
    new_data    JSONB,
    ip_address  INET,
    created_at  TIMESTAMP NOT NULL DEFAULT now()
);
CREATE INDEX idx_audit_user ON audit_log(user_name);
CREATE INDEX idx_audit_time ON audit_log(created_at);

-- Вспомогательная таблица учётных сессий для аудита подключений
CREATE TABLE audit_sessions (
    pid          INT PRIMARY KEY,
    user_name    VARCHAR(100),
    client_addr  INET,
    connected_at TIMESTAMP NOT NULL DEFAULT now()
);
