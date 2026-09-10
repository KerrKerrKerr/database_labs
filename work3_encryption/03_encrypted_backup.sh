#!/usr/bin/env bash
# ============================================================================
# РАБОТА 3. ШИФРОВАННЫЙ БЭКАП:  pg_dump | gzip | openssl enc (AES-256-CBC)
# Восстановление:  openssl dec | gunzip | psql
# Ключ — в файле (pass file), не в аргументах командной строки.
# ============================================================================
set -eu
H=127.0.0.1
DB="${1:-hospital}"
KEY=/var/lib/pgsql-tde/backup.key
OUT=/home/ker/bd_project/backups
TS=$(date +%Y%m%d_%H%M%S)
FILE="$OUT/${DB}_${TS}.sql.gz.enc"

# Ключ бэкапа (256 бит), если ещё нет
if [ ! -f "$KEY" ]; then
    sudo mkdir -p /var/lib/pgsql-tde
    sudo dd if=/dev/urandom of="$KEY" bs=32 count=1 2>/dev/null
    sudo chown "$(id -un):$(id -gn)" "$KEY"
    chmod 600 "$KEY"
    echo "Создан ключ бэкапа: $KEY"
fi

echo "== Шифрованный бэкап БД '$DB' -> $FILE"
# --exclude-schema=cron: лог pg_cron (job_run_details) — служебный, не данные
PGPASSWORD=hospital2026 pg_dump -h "$H" -U postgres -d "$DB" --exclude-schema=cron | gzip -9 | \
    openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -in - -out "$FILE" -pass file:"$KEY"
sudo chown "$(id -un):$(id -gn)" "$FILE"
chmod 600 "$FILE"
ls -lh "$FILE"
echo "Готово. Файл зашифрован AES-256-CBC (внутри gzip-дамп)."
