# РАБОТА 1. ЭТАП 4 — СИСТЕМА ЗАЩИТЫ БД «БОЛЬНИЦА» ОТ НЕСАНКЦИОНИРОВАННОГО ДОСТУПА

## 1. Реализованные в базе меры (PostgreSQL)

### 1.1. Разграничение доступа по ролям (принцип минимальных привилегий)
| Роль | Права |
|---|---|
| `admin_role` | все таблицы, все операции, BYPASSRLS |
| `doctor_role` | свои пациенты (RLS), без таблиц аудита |
| `patient_role` | только свои данные (RLS) |
| `guest_role` | только справочное: врачи, расписание, палаты |

Реализация: `03_auth_roles.sql` — групповые роли + `ROW LEVEL SECURITY`.

### 1.2. Скрытие персональных данных
- Врачи **не видят** пациентов других врачей (RLS-политика на `patients`,
  `patient_diagnoses`, `patient_stays`).
- Таблицы аудита (`audit_log`, `audit_sessions`) **не видны** врачам,
  пациентам и гостям — SELECT просто не выдан.
- Пациент видит только свою медкарту и своего лечащего врача.

### 1.3. Запрет простых паролей
Функция `fn_check_password_strength()` (см. `06_security_measures.sql`):
- минимум 8 символов;
- обязательны строчная, заглавная буква, цифра и спецсимвол;
- запрет включать в пароль свой логин.

Триггер `trg_users_password_policy` на таблице `users`:
- при создании/смене пароля проверяется, что пароль сохранён как bcrypt-хеш
  (`crypt(..., gen_salt('bf'))` из pgcrypto) — **в открытом виде пароли
  в БД не хранятся никогда**;
- при смене пароля автоматически обновляется `password_changed_at`.

### 1.4. Смена пароля каждый месяц
- Столбец `password_changed_at` в `users`.
- Функция `fn_users_with_expired_passwords()` — список пользователей,
  не менявших пароль более 30 дней (администратор).
- Функция `fn_check_login()`: при входе пароль старше 30 дней — вход
  разрешается, но возвращается требование смены пароля (приложение
  показывает окно смены).
- При успешном входе фиксируется `last_login` (время последнего входа).

### 1.5. Аудит всех действий
- Триггеры пишут в `audit_log`: кто (user_name), что (INSERT/UPDATE/DELETE),
  в какой таблице, данные до/после (JSONB), IP (`inet_client_addr()`),
  **время** (`created_at`).
- Аудит подключений: планировщик `pg_cron` раз в минуту вызывает
  `fn_capture_sessions()` → фиксирует `CONNECT` из `pg_stat_activity`;
  выход — `fn_log_disconnection(pid)` → `DISCONNECT`.
- Доступ к `audit_log` — только администратор.

### 1.6. Данные не удаляются (P.S. задания)
- Столбец `active` (1/0) во всех бизнес-таблицах.
- Триггер `trg_no_hard_delete` **запрещает** инструкцию `DELETE`
  (даёт исключение).
- Удаление — процедура `pr_soft_delete('таблица', id)`;
  восстановление — `pr_restore('таблица', id)`.

### 1.7. Защита на уровне сервера (рекомендации)
- `listen_addresses='localhost'` — сервер принимает соединения только с
  локальной машины (или из доверенной подсети).
- SSL: `ssl=on`, клиенты подключаются с `sslmode=require`.
- Ограничение длительности сессии: `idle_in_transaction_session_timeout = 5min`.
- Ограничение числа одновременных подключений: `max_connections`.
- Резервные копии только администратором (см. Этап 5).
- Отдельные логины на каждого сотрудника (не общий логин) — по логинам
  в аудите видно, кто что делал.

## 2. Демонстрация в psql

```sql
-- 1) Простой пароль отклоняется
SELECT fn_check_password_strength('123');              -- ошибка

-- 2) Сильный пароль принят
SELECT fn_check_password_strength('MyStr0ng!Pass');    -- true

-- 3) Прямой DELETE запрещён
DELETE FROM patients WHERE id = 1;                     -- EXCEPTION: ...pr_soft_delete

-- 4) Soft delete работает
CALL pr_soft_delete('patients', 1);
SELECT id, last_name, active FROM patients WHERE id = 1;   -- active = 0

-- 5) Врачи видят только своих пациентов
\c hospital dr_smirnov
SELECT last_name FROM patients;                        -- 3 записи (врача №1)

-- 6) Врач не видит аудит
SELECT * FROM audit_log;                               -- ERROR: permission denied

-- 7) Гость видит только врачей
\c hospital guest
SELECT last_name FROM patients;                        -- ERROR: permission denied
SELECT last_name FROM doctors;                         -- работает

-- 8) Протухшие пароли
SET ROLE admin;
SELECT * FROM fn_users_with_expired_passwords();
```
