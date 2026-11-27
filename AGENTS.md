# AGENTS.md — проект «Базы данных» (6 практических работ)

## ЗАДАЧА (исходная)
6 работ по базам данных. **Исходно задано под MS SQL — ЗАМЕНИТЬ на PostgreSQL + pgAdmin** (Работа 1).
Работа 6: **вместо C#/ASP.NET — Rust backend + html/css/js frontend**.
Активно использовать субагентов. Все команды фиксировать в .md-файлах (отчёты по работам).

| Работа | Тема | Статус |
|---|---|---|
| 1 | БД «Больница»: структура, тестовые данные, авторизация/роли, аудит, защита, бэкапы | **Готово** (все проверки пройдены, отчёт work1_hospital/README.md) |
| 2 | Репликация транзакций: 2 подписчика (вручную + по расписании 3-5 мин); слияние 3 БД (id, товар, цена, город) | **Готово** (отчёт work2_replication/README.md) |
| 3 | Шифрование столбцов (паспорт: серия/номер), TDE, шифрование бэкап-файла | **Готово** (отчёт work3_encryption/README.md) |
| 4 | БД «Библиотека» (biblioteka.txt): 7 таблиц (кириллица), 2 курсорные процедуры (глобальный курсор по книгам; читатели + стоимость) | **Готово** (пересоздано 2026-11-27, отчёт work4_library/README.md) |
| 5 | C# приложение: синхронизация файлового каталога (10-12 файлов) с БД (id, name_file, ext_file, date_file), меню, транзакции, обработчики ошибок | **Готово** (отчёт work5_csharp/README.md) |
| 6 | Web-приложение: Rust backend + html/css/js, CRUD по БД «Больница», авторизация перед входом, ORM-требования (имена без разделителей/нелатиницы, PK — счётчик) | **Готово** (отчёт work6_webapp/README.md) |

## ОКРУЖЕНИЕ
- ОС: Zorin OS 18.1 (Ubuntu 24.04 base), пользователь `ker` (sudo — работает, пароль вводили интерактивно; `sudo -n` НЕ работает).
- **PostgreSQL 16.15 НАТИВНЫЙ** (не docker! docker-контейнеры bd_pg/bd_pgadmin удалены):
  - сервис: `sudo systemctl status postgresql`, кластер `16/main`
  - **порт 5432** (был 5433 при установке, переведён: `sudo pg_conftool 16 main set port 5432`)
  - superuser: `postgres` / пароль `hospital2026` (ALTER USER выполнен)
  - data: `/var/lib/postgresql/16/main`, config: `/etc/postgresql/16/main/`
  - логи: `/var/log/postgresql/postgresql-16-main.log`
  - `shared_preload_libraries=pg_cron` (через ALTER SYSTEM), `cron.database_name=hospital` (ALTER SYSTEM, требует рестарта при смене)
  - pg_cron-расширение создаётся в БД `hospital` (01_structure.sql)
- **pgAdmin 9.17 установлен нативно** (apt): `pgadmin4`, `pgadmin4-web` (Apache, порт 80), `pgadmin4-desktop`. Web: http://localhost (Apache).
- Rust 1.92 (cargo/rustc в `~/.cargo/bin`), .NET 10 (`~/.dotnet/dotnet`), Python 3.12, gpg 2.4.4, losetup есть, cryptsetup НЕ установлен (для TDE-демо).
- Docker-движок есть, образы mssql/mysql/wordpress лежат — для проекта НЕ нужны.

## БД «БОЛЬНИЦА» (Работа 1) — ТЕКУЩЕЕ СОСТОЯНИЕ
Файлы в `/home/ker/bd_project/work1_hospital/`:
- `01_structure.sql` — 12 таблиц: departments, specializations, doctors, staff, patients, diseases, patient_diagnoses, rooms, patient_stays, work_schedule, users, audit_log (+audit_sessions). Все таблицы — LАТИНские snake_case имена, PK `INT/BIGINT GENERATED ALWAYS AS IDENTITY` (требование ORM из Работы 6). Столбец `active SMALLINT` (1/0) во всех бизнес-таблицах.
- `02_test_data.sql` — данные: departments 5, specializations 8, doctors 10, staff 8, patients 15, diseases 12, patient_diagnoses 18, rooms 10, patient_stays 12, work_schedule 70 (10 врачей × 7 дней DO-блок), users 7.
- `03_auth_roles.sql` — групповые роли `admin_role/doctor_role/patient_role/guest_role` (NOLOGIN); LOGIN: admin, dr_smirnov, dr_ivanova, dr_kuznetsov, p_ivanov, p_sidorova, guest. RLS на patients/patient_diagnoses/patient_stays/work_schedule. FUNKЦИИ `get_my_doctor_id()`/`get_my_patient_id()` — **SECURITY INVOKER + `current_user`** (патч 2026-09-18: работают и при прямом логине, и при `SET ROLE`; ранее SECURITY DEFINER + session_user — «0 строк» при SET ROLE, т.к. session_user не меняется). Ролям doctor/patient выдан SELECT ON users. Пациент **правит только свою** patients-запись: GRANT UPDATE + политика `patients_self_upd` (USING/WITH CHECK id = get_my_patient_id()).
- `04_audit.sql` — триггер fn_audit (AFTER INSERT/UPDATE/DELETE на 10 таблицах → audit_log: user_name=session_user, old/new JSONB, ip, время); fn_capture_sessions (pg_cron '*/1 * * * *' → CONNECT из pg_stat_activity); fn_log_disconnection(pid) → DISCONNECT.
- `05_soft_delete.sql` — триггер trg_no_hard_delete (BEFORE DELETE RAISE EXCEPTION на 11 таблицах); `pr_soft_delete(table, id)`, `pr_restore(table, id)` (whitelist таблиц, SECURITY INVOKER).
- `06_security_measures.sql` — `fn_check_password_strength` (>=8, upper/lower/digit/special, без логина в пароле); триггер trg_users_password_policy (bcrypt-формат, password_changed_at=now()); `fn_users_with_expired_passwords()` (30 дней); `fn_check_login(username, password)` (bcrypt compare + last_login + требование смены при >30 дней).
- `06_security.md` — отчёт Этапа 4 (меры защиты + демо-команды psql).
- `07_backup.sh` — бэкап только админом (проверка членства в admin_role), pg_dump -Fc в `/home/ker/bd_project/backups/`, retention 7 дней.
- `install_cron.sh` — crontab: ежедневный бэкап 03:00.
- `run_all.sh` — пересоздаёт БД hospital с нуля и применяет 01→06 по порядку. **ЗАПУЩЕН УСПЕШНО** (2026-09-07).
- `check_work1.sh` — **автоматическая самопроверка задания Работы 1** (не деструктивно, ~3.5 мин: структура, RLS по ролям, аудит DML+CONNECT pg_cron, политики, запрет DELETE, бэкап+cron). Выходной код = число FAIL.
- `Проверка_результатов.md` — ручной гайд «как увидеть результаты работы 1» (команды psql по пунктам задания + pgAdmin/web).
- `07_rls_write_access.sql` — **патч 2026-09-18** (подключён в `run_all.sh` после 06): UPDATE/INSERT-политики doctor_role на `patient_diagnoses` + `patient_stays`, привязка «только свои пациенты» (USING + WITH CHECK через `patients.doctor_id = get_my_doctor_id()`). Лечит «UPDATE 0» у врача: GRANT'ы были, а WRITE-политик RLS — нет. Проверено: свой `UPDATE 1` / чужой `UPDATE 0` / свой INSERT ок / чужой INSERT — RLS-error; e2e web 26/26 после патча.

### Пароли тестовых пользователей (БД + PG-роли)
admin/Admin2026! · dr_smirnov/DrSmirnov2026! · dr_ivanova/DrIvanova2026! · dr_kuznetsov/DrKuznetsov2026! · p_ivanov,P_sidorova/Patient2026! · guest/Guest2026! · postgres/hospital2026 (superuser)

### Проверено (ВСЁ OK, 2026-09-07)
- RLS: dr_smirnov видит 3 своих пациентов, dr_kuznetsov — свои 3; гость — 10 врачей, patients запрещён; p_ivanov — только себя (2 диагноза, 1 госпитализация). Админ (BYPASSRLS) видит 15.
- Врач не видит audit_log (permission denied).
- Прямой DELETE как admin — ловится триггером trg_no_hard_delete.
- pr_soft_delete/pr_restore: active 1→0→1.
- fn_check_login('dr_smirnov','DrSmirnov2026!') → t|OK (bcrypt).
- fn_check_password_strength('123') → «слишком короткий»; 'MyStr0ng!' → true.
- Аудит: DML (admin UPDATE patients, old/new JSONB, ip) + CONNECT dr_smirnov/guest 127.0.0.1 (pg_cron раз в минуту, без дублей — CTE new_sessions).
- Бэкап: `07_backup.sh hospital` → hospital_20260907_144658.dump (72K, 184 TOC entries, 42 таблицы); не-админ отклоняется; cron установлен (0 3 * * *).
- Отчёт: **work1_hospital/README.md** (все команды + результаты).

## ЛОВУШКИ (уже обожглись)
- **SECURITY DEFINER функции: `current_user` = владелец функции (postgres), а НЕ логин!** Для «кто логинился» — `session_user`; но `session_user` НЕ меняется при `SET ROLE` (меняется только `current_user`) → логика на `session_user` не видит «взятую» роль. **Патч 2026-09-18:** get_my_doctor_id()/get_my_patient_id() → **SECURITY INVOKER + `current_user`** (при прямом логине current_user=session_user — поведение web/psql не меняется; при SET ROLE — работает). Ролям doctor_role/patient_role выдан `SELECT ON users` (INVOKER читает users от имени вызывающего). `fn_audit` остаётся DEFINER+session_user (DML под SET ROLE в аудите пишется логин сессии — осознанно).
- **SET ROLE в psql**: `SET ROLE dr_ivanova` меняет `current_user`, НЕ `session_user` (он = логин подключения). RLS-идентичность проекта строится на `current_user` → «взять роль» в сессии работает. Альтернатива — `\c hospital <логин>` (новое подключение).
- pgcrypto: функция **`gen_salt('bf')`** (НЕ cryptgen_salt). Бcrypt: `crypt(pass, gen_salt('bf'))`, проверка `pass = crypt(pass, stored_hash)`.
- pg_cron: extension можно создавать только в БД из `cron.database_name` (теперь 'hospital'); требует `shared_preload_libraries=pg_cron` + рестарт.
- В строках RAISE EXCEPTION литеральный `%` — плейсхолдер («too few parameters»).
- Debian/Ubuntu postgres: при занятом 5432 кластеру дают 5433 — проверить `pg_lsclusters`.
- apt: dpkg мог быть прерван (iU-статус) → `sudo dpkg --configure -a`; кэш `/var/cache/apt/archives/msodbcsql18*.deb` был битым → удалить.
- **pg_cron «connection failed»**: по умолчанию cron.host=localhost → TCP+scram без пароля. Лечить: `ALTER SYSTEM SET cron.host='/var/run/postgresql'` (сокет, peer) ИЛИ в pg_hba: `host all postgres 127.0.0.1/32 trust` + `::1/128` (выполнено, reload). Лог: `/var/log/postgresql/postgresql-16-main.log`, детали job: `SELECT * FROM cron.job_run_details`.
- **BYPASSRLS не наследуется** через членство в группе: `ALTER ROLE admin BYPASSRLS` — на логин-роль!
- **bcrypt в SQL**: проверка — `сохранённый_хеш = crypt(введённый, сохранённый_хеш)` (НЕ `введённый = crypt(...)`).
- **pg_dump от не-superuser**: нужны SELECT на ВСЕХ секвенциях (`GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public`) и USAGE на схему pg_cron.
- pg_hba /etc/postgresql/16/main/pg_hba.conf: сейчас localhost (127.0.0.1, ::1) = trust (учебный стенд, т.к. pg_cron+скрипты).
- **Секвенции не сдвигаются при INSERT с OVERRIDING SYSTEM VALUE и явным id** → новые INSERT без id дают collision. Лечится setval (выполнено в 02_test_data.sql).
- `ALTER TABLE ... DISABLE TRIGGER` требует владельца таблицы (postgres), admin — нет. Имена триггеров soft delete: `trg_no_delete_<таблица>` (в work_schedule — trg_no_delete_schedule).
- **dm-crypt на ядре 7.0.0-28-generic нестабилен**: `cryptsetup` падает с "Error allocating crypto tfm (-ENOENT)" для ЛЮБОГО cipher (хотя `cryptsetup benchmark` и /proc/crypto в норме). Не тратьте время на LUKS-TDE — используйте pg_tde.
- **pg_tde**: нужен тег 1.0.0-beta2 (2.x — только Percona Server 17/18, требует access/xlog_smgr.h). Сборка: `git clone --branch 1.0.0-beta2 github.com/percona/pg_tde`, `git submodule update --init` (libkmip), зависимости meson/ninja/libssl-dev/libcurl4-openssl-dev/zlib1g-dev/liblz4-dev/libzstd-dev, `make USE_PGXS=1` + `sudo make install`. Функции: `pg_tde_list_all_key_providers()` (public schema, pipe-вывод), `pg_tde_is_encrypted('table')`, AM: `tde_heap_basic` (стабильный) / `tde_heap` (tech preview).
- **ALTER SYSTEM SET shared_preload_libraries** мог записать значение с ЛИШНИМИ кавычками (`'"pg_cron, pg_tde"'`) → PG не стартует ("could not access file"). Проверять `sudo cat /var/lib/postgresql/16/main/postgresql.auto.conf`.
- **pg_dump на БД с pg_cron/pg_tde**: для переноса в другую БД исключить `--exclude-schema=cron` (огромный лог job_run_details) + при restore отфильтровать строки CREATE/COMMENT EXTENSION pg_cron|pg_tde, GRANT ... ON SCHEMA cron, `cron.*`, `SET default_table_access_method = tde_heap_basic`.
- **lpad(int,...)** нет — кастить в text: `lpad((expr)::text, 10, '0')`.
- **`DECLARE ... CURSOR` / `MOVE ... FROM cursor` работают ТОЛЬКО в блоке транзакции** (BEGIN...COMMIT) — в autocommit psql: «DECLARE CURSOR can only be used in transaction blocks».
- **Семантика `MOVE ABSOLUTE n`** (проверено): курсор встаёт ПОСЛЕ n-й строки → следующая FETCH вернёт n+1. `FETCH ABSOLUTE n` вернёт именно n-ю. Не путать.
- `GENERATED ALWAYS AS IDENTITY` + явный id в INSERT → нужно `OVERRIDING SYSTEM VALUE` (иначе «cannot insert a non-DEFAULT value into column id»).
- **cargo/rustup: TLS «unexpected eof while reading» на crates.io** (IPv6-проблемы сети). curl при этом работает. Лечится сборкой по кэшу: `CARGO_REGISTRIES_CRATES_IO_PROTOCOL=git cargo build --release --offline` (git-индекс в `~/.cargo/registry/index/github.com-*` полон, .crate в кэше). Для новых зависимостей — может понадобиться повтор или git-протокол.
- **Playwright**: кэшированные браузеры в `~/.cache/ms-playwright/` (chromium-1140 = Chromium 130). Версия playwright из npm может требовать другой ревижен — запускать с `executablePath: '/home/ker/.cache/ms-playwright/chromium-1140/chrome-linux/chrome'`.
- **RLS «UPDATE 0»**: если у роли есть GRANT UPDATE/INSERT, но разрешающей политики для команд UPDATE/INSERT НЕТ (например, политика только `FOR SELECT`), PostgreSQL тихо фильтрует все строки → `UPDATE 0` БЕЗ ошибки. Диагностика: `SELECT tablename, policyname, cmd, qual, with_check FROM pg_policies WHERE tablename='…';`
- **`CREATE POLICY IF NOT EXISTS` — только PostgreSQL 17+**; на нашем PG 16 — синтаксическая ошибка. Идемпотентный вариант: `DROP POLICY IF EXISTS …; CREATE POLICY …`.

## РАБОТА 2 — СОСТОЯНИЕ (Готово)
Файлы в `/home/ker/bd_project/work2_replication/` (отчёт README.md):
- `01_replication_structure.sql` — в main `rep_changes(id, table_name, operation, row_id, payload JSONB, created_at, applied)` + триггеры trg_rep_* на 11 бизнес-таблицах.
- `setup_subscribers.sh` — пересоздаёт hospital_sub1/sub2 (структура 01_structure.sql + начальный снимок через COPY).
- `replication_agent.py` — пессимистично: pending из main → upsert (ON CONFLICT id DO UPDATE) / delete в каждом sub → applied=TRUE. Идемпотентен. **Патч (2026-09-10):** колонки upsert фильтруются по реальной схеме подписчика (`table_cols()`, кэш) — иначе падает на новой колонке в main (passport_number из Работы 3).
- `run_replication.sh` (вручную), `install_cron.sh` (cron `*/3 * * * *`, log replication_cron.log) — cron УСТАНОВЛЕН.
- Merge: `merge_structure.sql` (products + rep_changes + fn_touch_updated: updated_at=now() на UPDATE), `merge_setup.sh` (merge_src1/2/3 + merge_common + merge_log), `merge_agent.py` (ручной, LWW по updated_at, позиция в merge_log).
- Проверено: 4 вида изменений (INSERT/UPDATE/soft/hard DELETE) перенесены в оба sub; cron сам перенёс id=17; merge: 17 изм. → merge_common, конфликт id=12 решён LWW (победил более поздний).
- Демо: `demo_work2.sh` (полный прогон, ~4 мин).
- **ВАЖНО (порядок):** `demo_work2.sh` внутри запускает `work1_hospital/run_all.sh` (пересоздаёт hospital с нуля) → после него нужно заново применить Работу 3 (01_passport + 02_tde) и Работу 6 (db_prep.sql), затем прогнать агента репликации.

## РАБОТА 3 — СОСТОЯНИЕ (Готово)
Файлы в `/home/ker/bd_project/work3_encryption/` (отчёт README.md):
- `01_passport_encryption.sql` — столбец `patients.passport_number` (base64-шифр AES-256 pgcrypto). Ключ в `enc_keys` (32 байта, gen_random_bytes; SELECT — только postgres/admin). Функции `fn_encrypt_passport`/`fn_decrypt_passport`/`fn_get_passport`, процедура `pr_set_passport` (admin, doctor_role). Триггер `trg_passport_encrypt` (BEFORE INSERT/UPDATE: 10 цифр → шифрует). Данные: паспорта всем 17 пациентам.
- `02_tde_setup.sh` — **TDE через расширение pg_tde** (Percona, тег 1.0.0-beta2, собран из исходников → /usr/lib/postgresql/16/lib/pg_tde.so). `shared_preload_libraries='pg_cron, pg_tde'`; CREATE EXTENSION; key provider file (`/var/lib/postgresql/tde/keyring.file`, 600 postgres); principal key `hospital-master-key`; `ALTER TABLE patients/users SET access method tde_heap_basic`. Идемпотентен. Проверено: данные на диске зашифрованы (grep SECRET: heap=1, tde=0), RLS/auth работают.
- `03_encrypted_backup.sh` — `pg_dump --exclude-schema=cron | gzip -9 | openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass file:/var/lib/pgsql-tde/backup.key`.
- `04_restore_encrypted_backup.sh` — `openssl dec | gunzip | psql` в чистую БД + sed-фильтр (CREATE/COMMENT EXTENSION pg_cron & pg_tde, ON SCHEMA cron, cron\., SET default_table_access_method=tde_heap_basic) + сверка счётчиков (все OK: patients 17/17, doctors 10/10, users 7/7, work_schedule 69/69, rooms 10/10, departments 5/5).

## РАБОТА 4 — СОСТОЯНИЕ (Готово; пересоздано 2026-11-27)
Файлы в `/home/ker/bd_project/work4_library/` (отчёт README.md). БД `library`. **Источник — `library.sql` (он же biblioteka.txt), MS SQL-скрипт с 7 таблицами КИРИЛЛИЦЕЙ в двойных кавычках.**
- `01_structure.sql` — 7 таблиц: `"Авторы"`, `"Каталог"`, `"Книги"`(ISBN, Название_книги, Год_издания, Количество_страниц, Стоимость), `"База"`(ISBN×Id_автора m:n), `"Область_знаний"`(ISBN×Код_знаний m:n), `"Читатели"`, `"Экземпляр"`(Id_номер, Присутствие, Дата_выдачи, Дата_возврата, ISBN, Номер_чит_билета). PK-констрейнты `PK_*`, 6 FK как в источнике. Идемпотентно (DROP ... CASCADE → CREATE → ALTER ADD CONSTRAINT).
- `02_test_data.sql` — 167 INSERT: 25/24/13/24/24/12/45. Даты `CAST(0x........ AS Date)` → `DATE 'ГГГГ-ММ-ДД'` (little-endian, дни от 0001-01-01). **Семантика `"Присутствие"` (bit→boolean): TRUE = экземпляр СВОБОДЕН (в библиотеке), FALSE = ВЫДАН (на руках)** → «на руках» = `NOT "Присутствие"`.
- `00_checks.sql` — контрольные SELECT (числа по таблицам, экз. всего/на руках/свободно, книги по экземплярам, читатели со стоимостью, ИТОГО).
- `03_cursor_procedures.sql` — **2 процедуры с курсорами** (вызов `CALL ...`, вывод через `RAISE NOTICE`):
  - `pr_library_cursor_report()` — **задание 1**: сессионный курсор по `"Название_книги"` всех 24 книг; для каждой книги `COUNT(*)` экземпляров и `COUNT(*) FILTER ("Присутствие")` свободных (локальные переменные); накапливает ИТОГО; CLOSE + уничтожение. Итог: **24 названия, 45 экз., 35 свободно**.
  - `pr_reader_books_report()` — **задание 2**: курсор `Читатели LEFT JOIN Экземпляр(Присутствие=FALSE) LEFT JOIN Книги`; для каждого читателя — книг на руках и общая стоимость; ИТОГО стоимость всех взятых книг. Итог: **12 читателей, 10 книг, 10950 руб.**
  - `@@FETCH_STATUS` → `FOUND` (появляется только после первого FETCH — как предупреждает задание); `CURSOR GLOBAL` → сессионный `DECLARE ... CURSOR` верхнего уровня (вне DO/процедуры). `EXIT WHEN` в PG работает только внутри цикла → схема `LOOP FETCH ... EXIT WHEN NOT FOUND`.
- `setup_work4.sh [db]`, `demo_work4.sh [db]` — пересоздание БД и полное демо (проверки + обе процедуры + демо сессионного курсора: FETCH/NEXT/MOVE ABSOLUTE 8/RELATIVE -1/CLOSE). Отчёт: `work4_library/README.md`.
- **Нюанс источника:** у читателя 1007 (Аксенова Т.О.) `CAST(0xA29C0500 AS Date)` = 1007-12-12 — единственная неправдоподобная дата, перенесена дословно.

## РАБОТА 5 — СОСТОЯНИЕ (Готово)
Файлы в `/home/ker/bd_project/work5_csharp/` (отчёт README.md). Стек: .NET 10 + Npgsql 10.0.3, БД `files_db`.
- `FileSync/` — console app: `Program.cs` (меню 1-4 + try/catch), `Models/FileRecord.cs`, `Services/CatalogService.cs` (чтение каталога), `Services/DbService.cs` (SELECT + Sync в ОДНОЙ транзакции).
- `files(id IDENTITY, name_file, ext_file, date_file, UNIQUE(name_file,ext_file))`.
- Sync: добавлено (INSERT) / удалено (DELETE) / изменено (UPDATE по date_file, допуск 2 с); `SELECT ... FOR UPDATE`; COMMIT/ROLLBACK; счётчики.
- Ошибки: каталог (DirectoryNotFound/UnauthorizedAccess), БД (NpgsqlException).
- `setup_work5.sh` (files_db + test_catalog 12 файлов), `demo_work5.sh` (проверено: 12 добавлено; после 2 del + 1 add + touch → 1/2/1; ошибки каталога и БД).

## РАБОТА 6 — СОСТОЯНИЕ (Готово)
Файлы в `/home/ker/bd_project/work6_webapp/` (отчёт README.md). Стек: Rust (axum 0.8 + tokio-postgres + deadpool-postgres + bcrypt + chrono) + чистый HTML/CSS/JS. БД `hospital`.
- `API_SPEC.md` — спецификация REST API (30 эндпоинтов, точные SQL, матрица прав, детали backend/frontend).
- `db_prep.sql` — подготовка БД (идемпотентно): GRANT SELECT departments/patients/specializations/diseases на роли, UPDATE-политика RLS `patients_doctor_upd` (doctor_role), GRANT EXECUTE pr_soft_delete/pr_restore, GRANT SELECT diseases → patient_role/guest_role.
- `backend/` — axum app: `main.rs` (роутер), `state.rs` (AppState: service-пул от admin + sessions DashMap + пулы per-username; session_from_headers; require_role; user_client), `auth.rs` (login/logout/me, bcrypt), `departments.rs`/`doctors.rs`/`patients.rs`/`diagnoses.rs` (CRUD + soft delete/restore), `patients` — `passport_plain` только для admin (CASE current_user='admin'), `error.rs` (маппинг PgError: 23503→400, P0001→404).
- **Диагнозы (2026-11-13):** `backend/src/diagnoses.rs` — `GET/POST /api/diagnoses`, `GET/PUT/DELETE /api/diagnoses/{id}`, `POST /api/diagnoses/{id}/restore`, `GET /api/diseases` (справочник МКБ-10). Права — только через RLS БД (`diag_doctor`/`diag_doctor_ins`/`diag_doctor_upd`/`diag_own`), в SQL нет ручных `WHERE` по врачу. Врач создаёт диагноз своим пациентам, `doctor_id` берётся из `get_my_doctor_id()`; правка пациента не меняет. `frontend/diagnoses.html` + `initDiagnoses/openDiagForm` в app.js; кнопка «Диагнозы» в шапке всех страниц; колонка «Диагнозы» (`diagnoses.html?patient=<id>`) в таблице пациентов.
- `frontend/` — login/index/edit/delete/**diagnoses**.html + css/style.css + js/app.js (api() helper credentials same-origin, 401→login; ролевые кнопки; таблицы; «Показать удалённые» для admin; «Паспорт»). Favicon: favicon.ico/.svg/-16/-32.png + apple-touch-icon.png (подключены на всех страницах).
- **Двухуровневая авторизация**: backend-гард по роли (403) + подключение к PG от имени залогиненного пользователя (RLS фильтрует; невидимая строка → 404).
- `demo_work6.sh` (подготовка+сборка+запуск+смоук-тест API), `e2e_test.js` (Playwright, **36 проверок** — ВСЕ OK: 26 прежних + 10 по диагнозам; чек «с удалёнными» — динамический: активные + удалённые; очистка UI-Тест/Тест демо жёстким DELETE в начале/конце).
- **ФИНАЛЬНАЯ ПРОВЕРКА ВСЕХ 6 РАБОТ — 2026-09-10:** полный цикл на чистой системе пройден (см. /home/ker/bd_project/README.md §4). Найден и исправлен дефект агента репликации (новая колонка main vs схема sub). Матрица соответствия заданию: 28/28.
- Проверено: admin 17 пациентов (с passport_plain), doctor dr_smirnov 3 своих (RLS), guest 0/10; 403 на POST departments для doctor; soft delete/restore; паспорт 10 цифр; статика 200.
- **ПОВТОРНАЯ ПРОВЕРКА — 2026-09-18 (все 6 работ, живой стенд):** ✅ всё работает. Work1: `check_work1.sh` (RLS/аудит/CONNECT pg_cron/защита/бэкап/cron — OK). Work2: ручной агент + cron (*/3) перенесли изменения main→sub1/sub2, `applied=TRUE`. Work3: свежий круг 03+04 (restore 5/10/17/10/69/7), TDE t/t, паспорта расшифровываются. Work4: fund 30/20640.00 (как в отчёте); штрафы 410 при ставке 5 — выше 250 от 09-10, т.к. даты возврата фиксированы в прошлом (просрочка росла), пересчёт верен. Work5: dotnet build 0 err, sync 0/0/0→1/0/0→0/0/1→0/1/0, состояние восстановлено 1:1. Work6: backend :8080, e2e 26/26 (playwright 1.63 из npm + кэш chromium-1140). Подробности: /home/ker/bd_project/README.md §4а.
- **Нюанс:** web-backend держит пул постоянных PG-сессий per-username → в `audit_sessions` накапливаются строки живых пулов (не утечка); pg_cron их не чистит, пока соединение живо. Проверять очистку — сравнением с `pg_stat_activity`.

## ПЛАН ОСТАЛЬНОГО (черновые решения)
- **Работа 3**: таблица `patient_data` (patient full_name, passport_series/number зашифрованы pgcrypto: `encrypt((series||number)::bytea, key)`) + процедура расшифровки по ФИО; TDE-демо: отдельный PG-инстанс/таблспейс на LUKS-loop-устройстве (нужен cryptsetup: `sudo apt install cryptsetup`, losetup есть; либо таблспейс на GPG-зашифрованном каталоге — выбрать рабочее); шифрованный бэкап: `pg_dump | gpg -c` (AES256).
- **Работа 4**: создать `biblioteka.sql` (книги, читатели, экземпляры книг: id, book_id, reader_id NULL=свободна, цена у книги); 2 процедуры с глобальными курсорами (SQL-level `DECLARE ... GLOBAL CURSOR`), итоговые суммы. @@fetch_status ≈ проверка FOUND после FETCH.
- **Работа 5**: dotnet console (Npgsql) в `work5_csharp/`, test_catalog с 10-12 файлами, БД files_db, таблица files(id, name_file, ext_file, date_file); меню: 1) из БД 2) из каталога 3) синхронизация (транзакция, счётчики добавлено/удалено/изменено) 4) выход; try/catch на каталог/БД.
- **Работа 6**: Rust (axum + tokio-postgres) + статика (login.html, index.html, edit.html, delete.html, css, js); REST API; авторизация по `hospital.users` (bcrypt в Rust: crate bcrypt), сессия-cookie; роли управляют видимостью; soft delete через pr_soft_delete (DELETE не трогаем!). PK — IDENTITY счётчик (уже так).

## СТРУКТУРА КАТАЛОГОВ
```
/home/ker/bd_project/
├── AGENTS.md              (этот файл)
├── work1_hospital/        (скрипты выше)
├── work2_replication/     (создать)
├── work3_encryption/      (создать)
├── work4_library/         (создать; biblioteka.sql + курсоры)
├── work5_csharp/          (создать; dotnet app + test_catalog)
├── work6_webapp/          (создать; rust + static)
└── backups/               (бэкапы работы 1)
```
