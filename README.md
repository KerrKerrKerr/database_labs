# Проект «Базы данных» — 6 практических работ (PostgreSQL)

**Общий отчёт: что и как работает + проверка соответствия заданию.**

Исходно задание было сформулировано под **MS SQL** — по согласованию заменено на
**PostgreSQL 16 + pgAdmin** (Работа 1). Работа 6 — вместо C#/ASP.NET:
**Rust backend + html/css/js frontend**. Все команды зафиксированы в отчётах
каждой работы (`work*/README.md`). Субагенты использовались для Работы 6
(API design, backend, frontend) и проверок Работ 4–5.

---

## 1. Окружение

| Параметр | Значение |
|---|---|
| ОС | Zorin OS 18.1 (Ubuntu 24.04 base), пользователь `ker` |
| PostgreSQL | **16.15** (нативный, apt), порт **5432**, data `/var/lib/postgresql/16/main` |
| Суперпользователь | `postgres` / `hospital2026` |
| pgAdmin | 9.17 (нативный, apt) — web http://localhost (порт 80) |
| Расширения | pgcrypto, pg_cron (audit), pg_tde (TDE, Percona 1.0.0-beta2) |
| Стек приложений | Rust 1.92 (axum), .NET 10 (Npgsql), Python 3.12 (агенты репликации/merge) |
| БД на сервере | `hospital`, `hospital_sub1/2`, `merge_src1/2/3`, `merge_common`, `library`, `files_db` |

Тестовые логины «Больницы» (Работа 1): `admin/Admin2026!`, `dr_smirnov/DrSmirnov2026!`,
`dr_ivanova/DrIvanova2026!`, `dr_kuznetsov/DrKuznetsov2026!`, `p_ivanov`,`p_sidorova`/`Patient2026!`,
`guest/Guest2026!`.

---

## 2. Работы: что и как работает

### Работа 1 — БД «Больница» (`work1_hospital/`)

**Что:** учебная БД больницы: 12 бизнес-таблиц (departments, specializations, doctors,
staff, patients, diseases, patient_diagnoses, rooms, patient_stays, work_schedule, users,
audit_log + audit_sessions) + роли, RLS, аудит, защита, бэкапы.

**Как работает:**
- **Структура/данные:** `01_structure.sql` (12 таблиц, латинские snake_case имена,
  PK `GENERATED ALWAYS AS IDENTITY`, столбец `active` для soft delete) +
  `02_test_data.sql` (5 отделений, 10 врачей, 15 пациентов, 70 смен и т.д.).
- **Авторизация/роли:** 4 групповые роли `admin_role/doctor_role/patient_role/guest_role`
  (NOLOGIN) + 7 логин-ролей. Пароли — **bcrypt** (`gen_salt('bf')`).
  **RLS**: врач видит только своих пациентов (`doctor_id = get_my_doctor_id()`),
  пациент — себя, гость — только doctors/departments; `admin` — BYPASSRLS.
  Функции `get_my_*_id()` — SECURITY DEFINER на `session_user`.
- **Аудит:** триггер `fn_audit` на 10 таблицах → `audit_log` (кто, что, old/new JSONB, IP,
  время); `pg_cron`-задача `fn_capture_sessions` раз в минуту → `audit_sessions`
  (новые сессии, CONNECT в audit_log, очистка оборвавшихся).
- **Защита:** политика паролей (≥8, upper/lower/digit/special, без логина),
  запрет жёсткого DELETE (`trg_no_hard_delete`), `fn_check_login`,
  просрочка пароля 30 дней.
- **Бэкапы:** `07_backup.sh` (только админ, `pg_dump -Fc`, retention 7 дней) +
  cron `0 3 * * *`.

**Проверка (пересобрана с нуля 2026-09-10):** RLS admin=15 / dr_smirnov=3 /
dr_kuznetsov=3 / p_ivanov=1 / guest doctors=10 patients=0; аудит DML + CONNECT
(fоновая сессия dr_smirnov поймана pg_cron); `DELETE` поймал триггер;
`fn_check_login → (t,OK)`; бэкап 92K создан.

### Работа 2 — Репликация транзакций + слияние 3 БД (`work2_replication/`)

**Что:** «транзакционная репликация» MS SQL на PG: основная БД `hospital` +
2 подписчика (`hospital_sub1/2`) на том же сервере; плюс слияние 3 независимых
БД (товар: id, product, price, city) в одну общую.

**Как работает:**
- Триггеры `trg_rep_*` на 11 бизнес-таблицах пишут каждое изменение в журнал
  `rep_changes` (таблица, операция, id, payload JSONB, applied).
- **Агент** (`replication_agent.py`) переносит pending-изменения в оба подписчика
  (idempotent upsert `ON CONFLICT (id) DO UPDATE` / delete) и помечает applied.
  Колонки фильтруются по реальной схеме подписчика (новая колонка в main не ломает перенос).
- **Вариант 1 — вручную:** `run_replication.sh`. **Вариант 2 — по расписанию:**
  `install_cron.sh`, cron `*/3 * * * *` (каждые 3 мин).
- **Слияние:** 3 БД `merge_src1/2/3` (каждая со своим журналом) → `merge_agent.py`
  применяет изменения в `merge_common` **LWW по `updated_at`**; позиция каждой БД —
  в `merge_log`.

**Проверка:** полный `demo_work2.sh`: 4 вида изменений (INSERT/UPDATE/soft-DELETE/
hard-DELETE) перенесены в оба подписчика; cron **сам** перенёс пациента id=17
(ждём 3,5 мин); merge: 17 изменений из 3 БД → common, конфликт id=12 решён LWW
(2900.00, Санкт-Петербург). Итог: main/sub1/sub2 = 17 пациентов, pending=0.

### Работа 3 — Шифрование данных (`work3_encryption/`)

**Что:** шифрование столбца (паспорт), прозрачное шифрование таблицы (TDE),
шифрованный файл бэкапа.

**Как работает:**
- **Столбец:** `patients.passport_number` — base64-шифр **AES-256 (pgcrypto)**.
  Ключ в `enc_keys` (SELECT — только postgres/admin). Функции
  `fn_encrypt/decrypt_passport`, `fn_get_passport(patient_id)`,
  процедура `pr_set_passport` (admin, doctor); триггер шифрует при INSERT/UPDATE
  (проверка «10 цифр»).
- **TDE:** расширение **pg_tde** (Percona, собрано из исходников, тег 1.0.0-beta2):
  key provider `file`, principal key `hospital-master-key`,
  `ALTER TABLE patients/users SET access method tde_heap_basic`. Данные на диске —
  в шифре (доказано grep'ом по файлам heap: секрет в `tde_*`, а не в `*heap*`).
- **Бэкап:** `pg_dump --exclude-schema=cron | gzip -9 | openssl enc -aes-256-cbc`
  → `.enc`; восстановление — обратная цепочка + sed-фильтр (расширения, cron, AM)
  + сверка счётчиков.

**Проверка (на пересобранной БД):** 17 пациентов с зашифрованными паспортами;
TDE: patients/users → tde_heap_basic, `pg_tde_is_encrypted=t`; `.enc` 15K;
restore → `hospital_restore_test`: departments 5/5, doctors 10/10, patients 17/17,
rooms 10/10, work_schedule 69/69, users 7/7 — **все OK**.

### Работа 4 — БД «Библиотека» + курсоры (`work4_library/`)

**Что:** БД `library` (издатели, жанры, книги с ценой, читатели, экземпляры)
+ 2 процедуры с курсорами и итоговые суммы.

**Как работает:**
- `book_copies`: `reader_id NULL` = свободен; `reader_id + return_date NULL` = выдан;
  `return_date` заполнен = история. Итог: 30 экз. = 10 выдано + 3 возвращено + 17 свободно,
  4 просрочены (10/5/30/5 дней).
- `pr_fund_value()`: курсор по книгам (COUNT+FILTER), `LOOP/FETCH/EXIT WHEN NOT FOUND`
  → отчёт `fund_report` + ИТОГО: **30 экз., 20 640,00**.
- `pr_reader_debts_report(p_rate)`: курсор по читателям; книги/стоимость/просрочка/штраф
  → `reader_debts_report` + ИТОГО: **10 книг, 6 880,00; штрафы 250,00 (ставка 5) /
  500,00 (ставка 10)**.
- «Глобальный курсор» MS SQL (`DECLARE ... GLOBAL CURSOR`) в PG — сессионный
  `DECLARE ... CURSOR` (только в блоке транзакции): показан в демо
  (`FETCH 3` → 1-3, `FETCH NEXT` → 4, `MOVE/FETCH ABSOLUTE 8` → 8, `FETCH 2` → 9-10).
  Внутри процедур — локальные PL/pgSQL-курсоры (SQL-level DECLARE в теле функции
  PG невозможен) — документировано в README работы.

**Проверка:** пересоздана с нуля; все счётчики и суммы совпали с независимым
пересчётом.

### Работа 5 — C#-приложение: синхронизация каталог ↔ БД (`work5_csharp/`)

**Что:** .NET 10 приложение (Npgsql 10.0.3) синхронизирует файловый каталог
(12 файлов) с БД `files_db` (таблица `files(id IDENTITY, name_file, ext_file, date_file,
UNIQUE(name,ext))`).

**Как работает:** меню: `1) файлы из БД  2) файлы из каталога  3) синхронизация  4) выход`.
Синхронизация — **одна транзакция**: `SELECT ... FOR UPDATE`, затем INSERT (в каталоге
есть, в БД нет) / DELETE (в БД есть, в каталоге нет) / UPDATE date_file (mtime изменился,
допуск 2 с); COMMIT, при ошибке — ROLLBACK; вывод счётчиков «Добавлено/Удалено/Изменено».
Try/catch: каталог (`DirectoryNotFoundException`, `UnauthorizedAccessException`),
БД (`NpgsqlException`).

**Проверка:** Sync #1: **12 добавлено**; после удаления 2 файлов + добавления 1 +
`touch` 1: **1 добавлено, 2 удалено, 1 изменено**; нет каталога → «Ошибка каталога…»;
неверный порт БД → «Ошибка БД: Failed to connect…» (+ROLLBACK). Сборка: 0 ошибок/предупреждений.

### Работа 6 — Web-приложение «Больница» (Rust + html/css/js) (`work6_webapp/`)

**Что:** web-CRUD по БД «Больница» с авторизацией. Backend — **Rust**
(axum 0.8 + tokio-postgres + bcrypt), frontend — чистые **html/css/js** (4 страницы).

**Как работает:**
- **Авторизация (двухуровневая):** `POST /api/login` проверяет bcrypt-хеш из `users`;
  cookie `bd_session` (HttpOnly, SameSite=Lax, 8 ч), сессии в памяти. Дальше каждый
  запрос идёт в PG **от имени залогиненного PG-пользователя** (пул per-username) →
  **RLS сам фильтрует** (admin все / doctor своих / patient себя / guest пусто;
  невидимая строка → 404). Плюс ролевой гард на backend (403).
- **CRUD:** departments/doctors/patients — list/get/create/update/`DELETE`
  (soft через `pr_soft_delete`)/`restore`; паспорт — `pr_set_passport`
  (`passport_plain` в ответах — только admin, через `CASE current_user='admin'`).
- **Frontend:** `login.html`, `index.html` (3 таблицы, «Показать удалённые» — admin),
  `edit.html` (создание/редактирование + справочники + «Паспорт»), `delete.html`
  (удаление/восстановление). Кнопки скрываются по роли; `fetch` с
  `credentials:'same-origin'`; 401 → login.

**Проверка:** смоук-тест API (`demo_work6.sh`): логины 200/401, admin 17 пациентов
с паспортами, doctor 3 своих (RLS), guest пусто/10, 403 на запись для doctor,
soft delete/restore, валидация «10 цифр», статика 200. **E2E в headless-браузере
(`e2e_test.js`) — 26/26 проверок:** логин/неверный логин, видимость по ролям,
«Показать удалённые», полный CRUD через UI (создание → удаление → восстановление),
заполнение форм редактирования.

---

## 3. Соответствие заданию (матрица)

| # | Требование задания | Статус | Доказательство |
|---|---|:---:|---|
| 1 | PostgreSQL вместо MS SQL + pgAdmin | ✅ | PG 16.15 нативный (порт 5432), pgAdmin 9.17 web (порт 80) |
| 2 | Работа 1: структура БД «Больница» (таблицы, PK) | ✅ | 12 таблиц, snake_case, IDENTITY PK — `work1_hospital/01_structure.sql` |
| 3 | Работа 1: тестовые данные | ✅ | 5/8/10/8/15/12/18/10/12/70/7 — `02_test_data.sql` |
| 4 | Работа 1: авторизация (логин, пароль) | ✅ | 7 логин-ролей, bcrypt, `fn_check_login → (t,OK)` |
| 5 | Работа 1: роли и права (видимость по ролям) | ✅ | 4 групповые роли + RLS: admin 15 / doctor 3 / patient 1 / guest 10 врачей, 0 пациентов |
| 6 | Работа 1: аудит (изменения + сессии) | ✅ | `audit_log` (DML old/new + CONNECT), `audit_sessions` (pg_cron */1 мин, поймал живую сессию) |
| 7 | Работа 1: защита (политика паролей, запрет DELETE, ...) | ✅ | `trg_users_password_policy`, `trg_no_hard_delete` (поймал DELETE), просрочка 30 дн. |
| 8 | Работа 1: бэкапы (скрипт + расписание) | ✅ | `07_backup.sh` (admin-only, retention 7 дн.), cron `0 3 * * *`, dump 92K |
| 9 | Работа 2: репликация на 2 подписчика | ✅ | sub1/sub2, journal `rep_changes` + триггеры, агент (upsert/delete, идемпотентен) |
| 10 | Работа 2: вручную + по расписанию (3–5 мин) | ✅ | `run_replication.sh`; cron `*/3 * * * *` — сам перенёс пациента id=17 |
| 11 | Работа 2: все виды изменений | ✅ | INSERT/UPDATE/soft-DELETE/hard-DELETE перенесены в оба sub (pending=0, counts совпали) |
| 12 | Работа 2: слияние 3 БД (id, товар, цена, город) | ✅ | merge_src1/2/3 → merge_common, LWW, конфликт id=12 решён (2900.00, СПб), 17 изм. |
| 13 | Работа 3: шифрование столбца (паспорт) | ✅ | AES-256 pgcrypto, `enc_keys`, fn/pr_set_passport, триггер; 17 пациентов зашифровано |
| 14 | Работа 3: TDE (прозрачное шифрование таблиц) | ✅ | pg_tde: patients/users → tde_heap_basic; данные на диске в шифре (grep-доказательство) |
| 15 | Работа 3: шифрованный файл бэкапа | ✅ | openssl AES-256-CBC + gzip; restore с точной сверкой счётчиков (все OK) |
| 16 | Работа 4: БД «Библиотека» (книги, читатели, экземпляры, цена у книги) | ✅ | library: 4/4/10/16/8/30; `reader_id NULL`=свободен; 10/3/17 + 4 просроч. |
| 17 | Работа 4: 2 процедуры с курсорами + итоговые суммы | ✅ | `pr_fund_value` (20 640,00), `pr_reader_debts_report` (6 880,00; штрафы 250/500) |
| 18 | Работа 4: глобальный курсор + статус fetch | ✅ | сессионный `DECLARE ... CURSOR` в демо (FETCH 3/NEXT/ABSOLUTE 8/FETCH 2); `NOT FOUND` ≈ `@@FETCH_STATUS` |
| 19 | Работа 5: C#-приложение синхронизации каталог↔БД | ✅ | .NET 10 + Npgsql; files_db; 12 файлов; Sync: 12 → затем 1/2/1 |
| 20 | Работа 5: меню, транзакция, счётчики | ✅ | меню 1-4; одна транзакция COMMIT/ROLLBACK; счётчики «Добавлено/Удалено/Изменено» |
| 21 | Работа 5: обработчики ошибок (каталог/БД) | ✅ | try/catch DirectoryNotFound/UnauthorizedAccess/Npgsql (проверены: «Каталог не найден», «Failed to connect») |
| 22 | Работа 6: Rust backend + html/css/js (вместо C#/ASP.NET) | ✅ | axum 0.8 + tokio-postgres; 4 html + css + js, без фреймворков |
| 23 | Работа 6: авторизация перед входом | ✅ | login.html + bcrypt + cookie bd_session; 401 → redirect |
| 24 | Работа 6: CRUD по БД «Больница» | ✅ | 23 эндпоинта (3 сущности × CRUD + restore + паспорт); E2E CRUD через UI |
| 25 | Работа 6: роли управляют видимостью | ✅ | RLS per-user подключение: doctor 3 / patient 1 / guest 0; E2E 26/26 |
| 26 | ORM-требования: латинские имена без разделителей, PK — счётчик | ✅ | все таблицы snake_case латиница; PK `INT GENERATED ALWAYS AS IDENTITY` |
| 27 | Активное использование субагентов | ✅ | Работа 6: 3 субагента (API design / backend / frontend); проверки Работ 4–5 — субагенты |
| 28 | Все команды зафиксированы в .md-отчётах | ✅ | README.md в каждой work* + AGENTS.md (ловушки, состояние) |

**Итог: 28/28 требований выполнены.**

Отклонения (обоснованные, документированы):
1. **Работа 4:** «глобальный курсор» — в PG SQL-level `DECLARE ... CURSOR` невозможен
   в теле PL/pgSQL-функции, поэтому внутри процедур локальные PL/pgSQL-курсоры,
   а сессионный «глобальный» курсор показан в демо (§README работы).
2. **Работа 3:** TDE — через расширение **pg_tde** (Percona), а не LUKS-таблспейс:
   ядро 7.0.0-28 нестабильно с dm-crypt (`Error allocating crypto tfm`) — зафиксировано
   в AGENTS.md.
3. **Работа 2:** репликация — триггер-журнал + агент (аналог distribution/distribution
   agent MS SQL), а не streaming-репликация PG: задание про «репликацию транзакций»
   между БД на одном сервере, подход соответствует механике MS SQL.

---

## 4. Финальная проверка (2026-09-10)

Полный цикл на чистой системе:

1. `work1_hospital/run_all.sh` — пересоздание `hospital` с нуля (15 пациентов) ✅
2. `work2_replication/setup_subscribers.sh` + `merge_setup.sh` ✅
3. `work2_replication/demo_work2.sh` — 4 вида изменений → 2 sub (вручную + cron id=17) ✅
4. `work3_encryption/01_passport_encryption.sql` + `02_tde_setup.sh` — 17 паспортов, TDE ✅
5. `work6_webapp/db_prep.sql` — права + RLS-политика для web ✅
6. Агент репликации — паспортные изменения дошли в sub (агент не падает на новой колонке) ✅
7. `work3_encryption/03_encrypted_backup.sh` + `04_restore_...` — restore, счётчики 100% ✅
8. `work4_library/setup_work4.sh` + `demo_work4.sh` — счётчики/суммы ✅ (субагент)
9. `work5_csharp/demo_work5.sh` — 12 → 1/2/1, сборка 0 ошибок ✅ (субагент)
10. `work6_webapp/demo_work6.sh` + `e2e_test.js` — API смоук + **E2E 26/26** ✅

Найденный и устранённый при проверке дефект: агент репликации падал на изменении,
содержащем новую колонку (`passport_number` нет в подписчике) — добавлен фильтр
колонок по реальной схеме подписчика (`replication_agent.py`).

## 4а. Повторная проверка соответствия (2026-09-18)

Перепроверка ВСЕХ 6 работ на живом стенде (без пересборки БД) — всё работает,
матрица 28/28 подтверждена:

| Работа | Проверено 2026-09-18 | Результат |
|---|---|---|
| 1 | RLS по каждой роли (admin 17, dr_smirnov 3, dr_ivanova 4, dr_kuznetsov 4, p_ivanov 1, guest 0/10 врачей); audit_log закрыт врачу; жёсткий DELETE пойман; `pr_soft_delete/pr_restore` 1→0→1 + записи аудита со старыми/новыми; `fn_check_login` t\|OK / f; политика паролей; bcrypt 7/7; **живая фиксация CONNECT pg_cron < 1 мин**; job_run_details — succeeded; `07_backup.sh` → новый dump 176K; cron 03:00 (dump'ы 09-15, 09-16 в backups/) | ✅ |
| 2 | ручной агент: UPDATE patients id=15 в main → тот же в sub1 и sub2, `applied=TRUE`; **cron (*/3) сам перенёс** следующее изменение (< 3 мин), подписчики снова = main | ✅ |
| 3 | `passport_number` — base64-шифр, `fn_get_passport` → 10 цифр; `enc_keys` скрыт от врачей; `pg_tde_is_encrypted(patients/users)=t`; **свежий круг 03+04**: зашифрованный бэкап → restore в чистую БД, счётчики 5/10/17/10/69/7 — 100% совпадение | ✅ |
| 4 | `pr_fund_value`: 30 экз., 20640.00 руб. (как в отчёте); `pr_reader_debts_report`: 10 книг, 6880.00, штраф 410 (ставка 5) — выше, чем 250 от 09-10, т.к. даты возврата фиксированы в прошлом (просрочка росла: 82 дн × 5); пересчёт верен | ✅ |
| 5 | `dotnet build` 0 ошибок; живые прогоны: 0/0/0, add→1/0/0, touch→0/0/1, del→0/1/0, COMMIT в одной транзакции; состояние стенда восстановлено (11 строк = 11 файлов, mtime 1:1) | ✅ |
| 6 | backend :8080; API: admin 17 пациентов + passport_plain (10 цифр), dr_smirnov 3 (passport_plain=null), guest 10/0, 403/401, soft delete/restore через API; **e2e 26/26** (playwright 1.63 + кэш chromium-1140) | ✅ |

Состояние данных: 17 пациентов = 15 базовых + 2 (`Крылов` doctor 2, `Титова`
doctor 3) — созданы через web-API в демо Работы 6 (09-10), задокументировано;
поэтому у врачей-2/3 по 4 пациента. RLS сверялся с фактическими назначениями.

Найденный и устранённый при пользовании дефект (09-18): врач не мог писать
`patient_diagnoses`/`patient_stays` («UPDATE 0») — у doctor_role были GRANT'ы,
но RLS-политики только SELECT. Фикс: `work1_hospital/07_rls_write_access.sql`
(UPDATE/INSERT «только свои пациенты», подключён в `run_all.sh`); поведение
проверено (свой/чужой, UPDATE/INSERT), e2e web 26/26 после патча.

Второй дефект, найденный при пользовании (09-18): «взятие роли» в psql
(`SET ROLE dr_ivanova`) давало 0 строк по RLS-таблицам — функции
`get_my_doctor_id()`/`get_my_patient_id()` были `SECURITY DEFINER` +
`session_user`, а `session_user` при SET ROLE не меняется. Фикс в
`03_auth_roles.sql`: функции → **`SECURITY INVOKER` + `current_user`**
(+`SELECT ON users` для doctor/patient-ролей). Теперь `SET ROLE dr_ivanova`
→ 4 пациента, `SET ROLE p_ivanov` → только себя; прямой логин и web —
без изменений (e2e 26/26).

Функционал по просьбе пользователя (09-18): пациент **может править свою
запись** `patients` (имя/телефон и т.п.): GRANT UPDATE + политика
`patients_self_upd` (`FOR UPDATE ... USING/WITH CHECK (id = get_my_patient_id())`)
в `03_auth_roles.sql`. Проверено: свой `UPDATE 1`, чужой `UPDATE 0`,
`id` (IDENTITY) на чужой не переписать; e2e 26/26.

Новое: `work1_hospital/check_work1.sh` — автоматическая самопроверка Работы 1
(~3.5 мин, не деструктивно) и `work1_hospital/Проверка_результатов.md` —
ручной гайд «как увидеть результаты работы 1».

## 5. Быстрый старт (всё с нуля)

```bash
cd /home/ker/bd_project
bash work1_hospital/run_all.sh                 # БД hospital
bash work2_replication/setup_subscribers.sh    # + репликация, 2 подписчика
bash work3_encryption/01_passport_encryption.sql  # (через psql) + bash 02_tde_setup.sh
bash work6_webapp/demo_work6.sh                # web-приложение + смоук-тест
bash work2_replication/demo_work2.sh           # полный демо-прогон репликации (~4 мин)
# библиотеки и C#:
bash work4_library/demo_work4.sh
bash work5_csharp/demo_work5.sh
```

## 6. Структура репозитория

```
/home/ker/bd_project/
├── README.md              ← этот файл (общий отчёт + матрица соответствия)
├── AGENTS.md              (состояние, ловушки, окружение)
├── work1_hospital/        (01_structure…06_security, 07_backup.sh, run_all.sh, check_work1.sh, Проверка_результатов.md, README.md)
├── work2_replication/     (01_replication_structure.sql, setup/agent/merge, demo_work2.sh, README.md)
├── work3_encryption/      (01_passport_encryption.sql, 02_tde_setup.sh, 03/04 backup/restore, README.md)
├── work4_library/         (01_structure, 02_test_data, 03_cursor_procedures, demo_work4.sh, README.md)
├── work5_csharp/          (FileSync/ .NET, setup_work5.sh, demo_work5.sh, README.md)
├── work6_webapp/          (API_SPEC.md, db_prep.sql, backend/ Rust, frontend/, demo_work6.sh, e2e_test.js, README.md)
└── backups/               (dump и .enc-бэкапы)
```
