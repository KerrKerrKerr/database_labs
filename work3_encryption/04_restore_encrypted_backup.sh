#!/usr/bin/env bash
# ============================================================================
# РАБОТА 3. ВОССТАНОВЛЕНИЕ ШИФРОВАННОГО БЭКАПА
#   openssl dec (AES-256-CBC) | gunzip | psql -> в новую БД
# Использование: ./04_restore_encrypted_backup.sh <файл.enc> [имя_БД]
# ============================================================================
set -eu
H=127.0.0.1
FILE="${1:?укажите файл .enc}"
RESTORE_DB="${2:-hospital_restore_test}"
KEY=/var/lib/pgsql-tde/backup.key

echo "== Расшифровываем и восстанавливаем '$FILE' -> БД '$RESTORE_DB'"
# Убираем старую тестовую БД, если была
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d postgres -qc \
    "DROP DATABASE IF EXISTS $RESTORE_DB;"
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d postgres -qc \
    "CREATE DATABASE $RESTORE_DB;"

# Восстановление в «чистую» БД. Фильтруем серверные расширения, которые
# не переносятся на другую БД: pg_cron (только в cron.database_name) и
# pg_tde (TDE-ключи/AM настраиваются отдельно) — таблицы вернутся как heap.
openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -in "$FILE" -pass file:"$KEY" | \
    gunzip | \
    sed -e '/CREATE EXTENSION IF NOT EXISTS pg_cron/d' \
        -e '/CREATE EXTENSION IF NOT EXISTS pg_tde/d' \
        -e '/COMMENT ON EXTENSION pg_cron/d' \
        -e '/COMMENT ON EXTENSION pg_tde/d' \
        -e '/ON SCHEMA cron/d' \
        -e '/cron\./d' \
        -e '/SET default_table_access_method = tde_heap_basic/d' | \
    PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d "$RESTORE_DB" -q -v ON_ERROR_STOP=1

echo "== Проверка: совпадение строк оригинала и восстановленного =="
for T in departments doctors patients rooms work_schedule users; do
    A=$(PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -tAc "SELECT count(*) FROM $T;")
    B=$(PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d "$RESTORE_DB" -tAc "SELECT count(*) FROM $T;")
    [ "$A" = "$B" ] && R=OK || R="РАСХОЖДЕНИЕ($A/$B)"
    printf "   %-16s orig=%-4s restore=%-4s %s\n" "$T" "$A" "$B" "$R"
done
echo "Восстановлено в '$RESTORE_DB'. (Для чистоты можно: DROP DATABASE $RESTORE_DB;)"
