# РАБОТА 3. ШИФРОВАНИЕ ДАННЫХ (PostgreSQL 16)

Три уровня защиты: **1)** шифрование столбца (паспорт), **2)** TDE — шифрование целых
таблиц на уровне хранения, **3)** шифрованный бэкап-файл.

## 1. Шифрование столбца `patients.passport_number` (pgcrypto, AES-256)

- В столбце лежит только **base64-цифротекст**; открытое значение — через функцию.
- Ключ AES-256 (32 байта) хранится в таблице `enc_keys` (читают только postgres/admin).
- Запись открытым текстом автоматически шифруется триггером `trg_passport_encrypt`
  (если значение — 10 цифр) или явно через `pr_set_passport()`.

```sql
-- применить (к hospital):
psql -h 127.0.0.1 -U postgres -d hospital -f 01_passport_encryption.sql

-- установить паспорт (врач/админ):
CALL pr_set_passport(17, '9876543210');
-- прочитать в открытом виде (админ):
SELECT id, last_name, fn_get_passport(id) AS паспорт
FROM patients WHERE id IN (1,2,16);
-- что в столбце (шифр):
SELECT id, passport_number FROM patients WHERE id=1;
-- гость не видит ключ:
psql -h 127.0.0.1 -U guest -d hospital -c "SELECT * FROM enc_keys;";
--   -> ERROR: permission denied for table enc_keys
```

Проверено: в столбце base64 (напр. `/u33Kfyk3HbNKkHwoC7eAg==`), `fn_get_passport`
возвращает исходные 10 цифр; врач шифрует, гость не видит ключ, триггер шифрует
прямую вставку открытого текста.

## 2. TDE — прозрачное шифрование таблиц (pg_tde, Percona)

Расширение **pg_tde** шифрует целые таблицы на уровне storage manager (AES-256):
на диске — только шифртекст, в SQL данные прозрачны. Собрано из исходников
(percona/pg_tde, тег 1.0.0-beta2 — поддерживает community PG 16) и установлено
в `/usr/lib/postgresql/16/lib/pg_tde.so`.

Шифруются таблицы: **patients** (паспорта) и **users** (пароли) — access method `tde_heap_basic`.

```bash
./02_tde_setup.sh
#   1) pg_tde в shared_preload_libraries (+ рестарт при смене)
#   2) CREATE EXTENSION pg_tde
#   3) key provider (файл) + principal key
#   4) ALTER TABLE patients/users SET access method tde_heap_basic
```

Ключ — в keyring-файле `/var/lib/postgresql/tde/keyring.file` (права 600, postgres).

**Доказательство шифрования на диске** (создаём две таблицы с одинаковыми данными):
```sql
CREATE TABLE tde_demo_open (v TEXT);           -- обычный heap
INSERT INTO tde_demo_open VALUES ('SECRET_PHONE_+79991234567');
CREATE TABLE tde_demo_enc (v TEXT) USING tde_heap_basic;
INSERT INTO tde_demo_enc VALUES ('SECRET_PHONE_+79991234567');
CHECKPOINT;
```
```bash
# путь к файлу: SELECT pg_relation_filepath('tde_demo_open');
sudo grep -c 'SECRET' /var/lib/postgresql/16/main/base/<dboid>/<файл_open>   # -> 1 (виден)
sudo grep -c 'SECRET' /var/lib/postgresql/16/main/base/<dboid>/<файл_enc>    # -> 0 (шифр)
```
Проверено: в файле heap строка видна, в файле `tde_heap_basic` — нет.
После TDE RLS/аудит/авторизация продолжают работать (dr_smirnov — 3 пациента,
`fn_check_login` — (t,OK)).

> Альтернативный классический TDE — tablespace на LUKS-томе (`cryptsetup`), но на
> ядре 7.0.0-28 dm-crypt не стабильно (ошибка аллокации crypto tfm), поэтому выбран
> нативный pg_tde.

## 3. Шифрованный бэкап (pg_dump | gzip | openssl AES-256-CBC)

```bash
./03_encrypted_backup.sh hospital
#   -> /home/ker/bd_project/backups/hospital_<ts>.sql.gz.enc (AES-256-CBC, внутри gzip)
#   ключ: /var/lib/pgsql-tde/backup.key (32 байта, права 600)

./04_restore_encrypted_backup.sh <файл.enc | имя_БД> hospital_restore_test
#   если передано имя БД (hospital) — берётся самый свежий hospital_*.sql.gz.enc из backups/
#   ошибка ключа/повреждение файла ловится ДО удаления целевой БД (pipefail + gzip -t)
#   openssl dec | gunzip | psql  (+ фильтр pg_cron/pg_tde для «чистой» БД)
#   сверяет количество строк оригинала и восстановленного
```

Проверено: в `.enc`-файле нет строк `SECRET`/`hospital` (начинается с заголовка
`Salted__`); восстановление в `hospital_restore_test` — все таблицы совпадают
(patients 17/17, doctors 10/10, users 7/7, work_schedule 69/69, rooms 10/10, departments 5/5).

## Файлы

| Файл | Назначение |
|---|---|
| 01_passport_encryption.sql | шифрование столбца passport_number (pgcrypto) + данные |
| 02_tde_setup.sh | настройка TDE (pg_tde): расширение, ключ, шифрование таблиц |
| 03_encrypted_backup.sh | шифрованный бэкап (pg_dump\|gzip\|openssl) |
| 04_restore_encrypted_backup.sh | восстановление шифрованного бэкапа + сверка |

## Итог
- **Пароли** — bcrypt (Работа 1) + таблица `users` под TDE.
- **Паспорт** — AES-256 (pgcrypto) в столбце + таблица `patients` под TDE.
- **TDE** — pg_tde, целые таблицы зашифрованы на диске.
- **Бэкап** — файл зашифрован AES-256-CBC, восстановление проверено.
