# РАБОТА 1. БАЗА ДАННЫХ «БОЛЬНИЦА» (PostgreSQL 16 + pgAdmin)

> В задании требовался MS SQL — по условию заменён на **PostgreSQL** (сервер) и **pgAdmin** (клиент).

## 1. Что реализовано

| Этап | Результат |
|---|---|
| 1. Структура БД | 12 таблиц + связи (ВНУТРЕННИЕ КЛЮЧИ), столбец `active` (soft delete) |
| 2. Тестовые данные | doctors 10, staff 8, patients 15, diseases 12, diagnoses 18, rooms 10, stays 12, schedule 70, users 7 |
| 3. Авторизация | роли admin/doctor/patient/guest, RLS, аудит действий и подключений |
| 4. Защита БД | политика паролей, смена раз в 30 дней, bcrypt, аудит, минимальные права (см. 06_security.md) |
| 5. Бэкапы | pg_dump только админом, вручную и по cron (ежедневно 03:00), хранение 7 дней |
| P.S. | `DELETE` запрещён триггером, удаление — процедура `pr_soft_delete(table, id)` |

## 2. Справочник таблиц (БД `hospital`)

| Таблица | Назначение |
|---|---|
| departments / specializations | справочники отделений, специальностей |
| doctors | врачи (специальность, отделение, телефон, оклад) |
| staff | другой персонал (медсёстры, санитары, лаборанты) |
| patients | пациенты; `doctor_id` — лечащий врач |
| diseases / patient_diagnoses | справочник заболеваний (МКБ) и медкарты пациентов |
| rooms / patient_stays | палаты и госпитализации (кровать, даты) |
| work_schedule | расписание смен врачей (поликлиника/стационар/дежурство) |
| users | пользователи: логин, bcrypt-хеш, роль, связь с врачом/пациентом |
| audit_log / audit_sessions | журнал аудита (DML + CONNECT/DISCONNECT) |

## 3. Команды развёртывания (все)

```bash
# --- один раз: установка сервера (выполнено) ---
sudo apt update
sudo apt install -y postgresql postgresql-contrib postgresql-16-cron
sudo systemctl status postgresql
sudo pg_conftool 16 main set port 5432
sudo -u postgres psql -c "ALTER SYSTEM SET shared_preload_libraries='pg_cron';" \
                     -c "ALTER SYSTEM SET cron.database_name='hospital';" \
                     -c "ALTER USER postgres PASSWORD 'hospital2026';"
sudo systemctl restart postgresql
# pgAdmin: уже установлен (apt: pgadmin4, pgadmin4-web — http://localhost)

# --- развёртывание БД (создаёт hospital с нуля) ---
cd /home/ker/bd_project/work1_hospital
./run_all.sh

# --- бэкапы ---
./07_backup.sh hospital        # ручной запуск (только админ)
./install_cron.sh              # расписание: ежедневно в 03:00
pg_restore --list backups/hospital_*.dump   # проверка бэкапа
```

## 4. Проверка работы (команды и результат)

```bash
H=127.0.0.1
# 4.1 Врач видит ТОЛЬКО своих пациентов (3 из 15)
PGPASSWORD=DrSmirnov2026! psql -h $H -U dr_smirnov -d hospital -c "SELECT last_name FROM patients;"
#   → Петров, Сидорова, Васильев
# 4.2 Врач не видит таблицу аудита
PGPASSWORD=DrSmirnov2026! psql -h $H -U dr_smirnov -d hospital -c "SELECT * FROM audit_log;"
#   → ERROR: permission denied for table audit_log
# 4.3 Гость видит врачей, но не пациентов
PGPASSWORD=Guest2026! psql -h $H -U guest -d hospital -c "SELECT count(*) FROM doctors;"     # → 10
PGPASSWORD=Guest2026! psql -h $H -U guest -d hospital -c "SELECT count(*) FROM patients;"    # → ERROR
# 4.4 Пациент видит только свою медкарту
PGPASSWORD=Patient2026! psql -h $H -U p_ivanov -d hospital -c "SELECT * FROM patients;"      # → 1 запись
# 4.5 Прямой DELETE запрещён (даже админу)
PGPASSWORD=Admin2026! psql -h $H -U admin -d hospital -c "DELETE FROM patients WHERE id=1;"
#   → ERROR: Прямое удаление (DELETE) запрещено: используйте процедуру pr_soft_delete(«таблица», id)
# 4.6 Soft delete / восстановление
PGPASSWORD=Admin2026! psql -h $H -U admin -d hospital \
  -c "CALL pr_soft_delete('patients', 1);" -c "SELECT last_name, active FROM patients WHERE id=1;" \
  -c "CALL pr_restore('patients', 1);"
#   → active: 1 → 0 → 1
# 4.7 Авторизация (bcrypt)
PGPASSWORD=Admin2026! psql -h $H -U admin -d hospital -c "SELECT * FROM fn_check_login('dr_smirnov','DrSmirnov2026!');"
#   → t | OK
# 4.8 Аудит: DML
PGPASSWORD=hospital2026 psql -h $H -U postgres -d hospital \
  -c "SELECT user_name, action, table_name, old_data, new_data, ip_address, created_at FROM audit_log ORDER BY id DESC LIMIT 5;"
# 4.9 Аудит подключений (pg_cron, раз в минуту): CONNECT фиксируется автоматически
#   (создаём сессию и ждём минуту:  PGPASSWORD=DrSmirnov2026! psql -h $H -U dr_smirnov -d hospital -c "SELECT pg_sleep(70);" &)
```

Результаты: врач=3 пациента, гость=10 врачей, пациент=1 запись, админ=15; audit_log фиксирует
`admin UPDATE patients` (старые/новые данные в JSONB), `dr_smirnov CONNECT 127.0.0.1`, `guest CONNECT`.

## 5. Бэкапы

```bash
$ ./07_backup.sh hospital
Бэкап создан: /home/ker/bd_project/backups/hospital_20260907_144658.dump (72K)
Всего копий: 1 (хранение 7 дн.)

$ ./07_backup.sh hospital   # при PG_ADMIN_USER=dr_smirnov
ОШИБКА: резервное копирование разрешено только администратору (логин dr_smirnov не входит в admin_role).

$ crontab -l
0 3 * * * /home/ker/bd_project/work1_hospital/07_backup.sh hospital >> .../backup_cron.log 2>&1
```

## 6. Пароли тестовых пользователей

| Логин | Роль | Пароль |
|---|---|---|
| admin | администратор | Admin2026! |
| dr_smirnov / dr_ivanova / dr_kuznetsov | врачи | DrSmirnov2026! / DrIvanova2026! / DrKuznetsov2026! |
| p_ivanov / p_sidorova | пациенты | Patient2026! |
| guest | гость | Guest2026! |
| postgres (superuser) | — | hospital2026 |

## 7. Особенности реализации (важно)

1. **RLS**: политики на patients / patient_diagnoses / patient_stays / work_schedule.
   Пациент может **править только свою запись** `patients`
   (`patients_self_upd`: `FOR UPDATE ... USING/WITH CHECK (id = get_my_patient_id())`;
   GRANT UPDATE на patients выдан patient_role). Чужие строки не видны, `id`
   (IDENTITY) на чужой не переписать.
   Функции `get_my_doctor_id()`, `get_my_patient_id()` — `SECURITY INVOKER`,
   читают логин через **`current_user`** (патч 2026-09-18): так «взятие роли»
   через `SET ROLE` в psql работает корректно (ранее `SECURITY DEFINER` +
   `session_user`: `session_user` не меняется при SET ROLE → 0 строк).
   Ролям `doctor_role`/`patient_role` выдан `SELECT ON users` — функции
   (INVOKER) читают таблицу от имени вызывающего.
2. **БYPASSRLS** выдан логин-роли `admin` (через членство в группе не наследуется).
3. **pg_cron**: `shared_preload_libraries=pg_cron`, `cron.database_name=hospital`,
   job `audit-capture-sessions` — `*/1 * * * *`. Подключение pg_cron по сокету
   (`cron.host='/var/run/postgresql'`), в pg_hba — trust для localhost (учебный стенд).
4. **Пароли** — bcrypt: `crypt(пароль, gen_salt('bf'))`, проверка `хеш = crypt(введённый, хеш)`.
5. **Аудит** — триггеры `fn_audit` (AFTER INSERT/UPDATE/DELETE, 10 таблиц) +
   `fn_capture_sessions()` (pg_cron) + `fn_log_disconnection(pid)`.

## 7а. Написание врача в клинические таблицы (патч 2026-09-18)

**Было:** у `doctor_role` были GRANT SELECT/UPDATE/INSERT на `patient_diagnoses`
и `patient_stays`, но RLS-политики — только SELECT. Для команд UPDATE/INSERT
PostgreSQL не находит разрешающей политики → строки невидимы →
**`UPDATE 0` без ошибки** (симптом «не могу изменить то, что должен»).

**Стало (`07_rls_write_access.sql`, подключён в `run_all.sh`):**

| Политика | Таблица | Что даёт |
|---|---|---|
| `diag_doctor_upd` | patient_diagnoses | врач **редактирует** диагнозы только своих пациентов |
| `diag_doctor_ins` | patient_diagnoses | врач **ставит** диагнозы только своим пациентам |
| `stays_doctor_upd` | patient_stays | врач **ведёт** госпитализации только своих пациентов |
| `stays_doctor_ins` | patient_stays | врач **заводит** госпитализации только своих пациентов |

Привязка «свой пациент» — та же, что у SELECT: `patient_id IN (SELECT id FROM
patients WHERE doctor_id = get_my_doctor_id())` (и в USING, и в WITH CHECK).

**Проверка (dr_smirnov, пациенты 1–3 — свои; 4+ — чужие):**
- `UPDATE ... WHERE id=1` (свой) → `UPDATE 1` ✅
- `UPDATE ... WHERE id=8` (чужой) → `UPDATE 0` (фильтруется) ✅
- `INSERT ... patient_id=1` (свой) → `INSERT 0 1` ✅
- `INSERT ... patient_id=4` (чужой) → `ERROR: new row violates row-level security policy` ✅
- то же для `patient_stays` ✅

Важно: `CREATE POLICY IF NOT EXISTS` в PG 16 **нет** (добавлено в 17) — в патче
используется `DROP POLICY IF EXISTS … ; CREATE POLICY …` (идемпотентно).

## 8. Файлы

| Файл | Назначение |
|---|---|
| 01_structure.sql | структура (12 таблиц, FK, индексы, pgcrypto, pg_cron) |
| 02_test_data.sql | тестовые данные |
| 03_auth_roles.sql | роли, пользователи, GRANT, RLS |
| 04_audit.sql | триггеры аудита, pg_cron job |
| 05_soft_delete.sql | запрет DELETE + pr_soft_delete/pr_restore |
| 06_security_measures.sql | политика паролей, fn_check_login |
| 06_security.md | отчёт Этапа 4 (меры защиты) |
| 07_backup.sh / install_cron.sh | бэкапы (ручной + cron) |
| run_all.sh | полная развёртка с нуля |
| check_work1.sh | автоматическая самопроверка задания (не деструктивно, ~3.5 мин) |
| Проверка_результатов.md | ручной гайд «как увидеть результаты работы 1» |
| 07_rls_write_access.sql | **патч 2026-09-18**: UPDATE/INSERT-политики doctor_role на patient_diagnoses и patient_stays (только свои пациенты) — лечит «UPDATE 0» |
