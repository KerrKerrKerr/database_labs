#!/usr/bin/env bash
# ============================================================================
# РАБОТА 3. ВОССТАНОВЛЕНИЕ ШИФРОВАННОГО БЭКАПА
#   openssl dec (AES-256-CBC) | gunzip | psql -> в новую БД
# Использование: ./04_restore_encrypted_backup.sh <файл.enc | имя_БД> [имя_БД]
#   Если передано имя БД (например, hospital) — берётся самый свежий
#   бэкап hospital_*.sql.gz.enc из каталога backups.
# ============================================================================
set -euo pipefail
H=127.0.0.1
ARG="${1:?укажите файл .enc или имя БД}"
RESTORE_DB="${2:-hospital_restore_test}"
KEY=/var/lib/pgsql-tde/backup.key
BACKUP_DIR=/home/ker/bd_project/backups

# --- 1. Определяем файл бэкапа ---------------------------------------------
if [ -f "$ARG" ]; then
    FILE="$ARG"
else
    FILE=$(ls -1t "$BACKUP_DIR/${ARG}"_*.sql.gz.enc 2>/dev/null | head -n1 || true)
    if [ -z "$FILE" ]; then
        echo "ОШИБКА: '$ARG' — не файл, и в $BACKUP_DIR нет бэкапов '${ARG}_*.sql.gz.enc'" >&2
        echo "Использование: $0 <файл.enc | имя_БД> [имя_БД_для_восстановления]" >&2
        exit 1
    fi
    echo "== '$ARG' — имя БД, берём самый свежий бэкап: $FILE"
fi

[ -r "$FILE" ] || { echo "ОШИБКА: нет доступа к файлу '$FILE'" >&2; exit 1; }
[ -r "$KEY" ]  || { echo "ОШИБКА: нет ключа '$KEY'" >&2; exit 1; }

# --- 2. Расшифровываем во временный файл и проверяем целостность -----------
# Так ошибка ключа/повреждения файла видна ДО удаления целевой БД.
TMP=$(mktemp "${TMPDIR:-/tmp}/hospital_restore_XXXXXX.sql.gz")
trap 'rm -f "$TMP"' EXIT

echo "== Расшифровываем '$FILE' -> БД '$RESTORE_DB'"
if ! openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 \
        -in "$FILE" -out "$TMP" -pass file:"$KEY"; then
    echo "ОШИБКА: не удалось расшифровать '$FILE' (неверный ключ или файл повреждён)" >&2
    exit 1
fi
if ! gzip -t "$TMP" 2>/dev/null; then
    echo "ОШИБКА: после расшифровки невалидный gzip — файл повреждён или ключ не тот" >&2
    exit 1
fi
echo "   OK: расшифровка и gzip-целостность проверены ($(du -h "$TMP" | cut -f1))"

# --- 3. Пересоздаём целевую БД ---------------------------------------------
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d postgres -qc \
    "DROP DATABASE IF EXISTS $RESTORE_DB;"
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d postgres -qc \
    "CREATE DATABASE $RESTORE_DB;"

# Восстановление в «чистую» БД. Фильтруем серверные расширения, которые
# не переносятся на другую БД: pg_cron (только в cron.database_name) и
# pg_tde (TDE-ключи/AM настраиваются отдельно) — таблицы вернутся как heap.
gunzip -c "$TMP" | \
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
