#!/usr/bin/env bash
# ============================================================================
# РАБОТА 1. ЭТАП 5. РЕЗЕРВНОЕ КОПИРОВАНИЕ БД «БОЛЬНИЦА»
#
# Запускать МОЖЕТ ТОЛЬКО АДМИНИСТРАТОР (проверяется по роли в БД).
#   - ручной запуск:   ./backup.sh [имя_бд]
#   - по расписанию:   ./install_cron.sh   (ежедневно в 03:00)
# Шифрованный бэкап (Работа 3, з.3): ./encrypted_backup.sh [имя_бд]
# ============================================================================
set -u

PG_HOST="${PG_HOST:-127.0.0.1}"
PG_PORT="${PG_PORT:-5432}"
PG_ADMIN_USER="${PG_ADMIN_USER:-admin}"
PG_ADMIN_PASSWORD="${PG_ADMIN_PASSWORD:-Admin2026!}"
DB_NAME="${1:-hospital}"
BACKUP_DIR="/home/ker/bd_project/backups"
RETENTION_DAYS=7
STAMP="$(date +%Y%m%d_%H%M%S)"

mkdir -p "$BACKUP_DIR"

# ---------------------------------------------------------------------------
# Проверка: текущий пользователь — администратор?
# ---------------------------------------------------------------------------
IS_ADMIN=$(PGPASSWORD="$PG_ADMIN_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_ADMIN_USER" -d "$DB_NAME" -tAc \
    "SELECT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname = 'admin_role' AND pg_has_role(r.oid, 'member'))" 2>/dev/null)

if [ "$IS_ADMIN" != "t" ]; then
    echo "ОШИБКА: резервное копирование разрешено только администратору (логин $PG_ADMIN_USER не входит в admin_role)."
    exit 1
fi

# ---------------------------------------------------------------------------
# Создание копии (pg_dump, кастомный формат)
# ---------------------------------------------------------------------------
FILE="$BACKUP_DIR/${DB_NAME}_${STAMP}.dump"
if ! pg_dump -h "$PG_HOST" -p "$PG_PORT" -U "$PG_ADMIN_USER" -Fc "$DB_NAME" -f "$FILE"; then
    echo "ОШИБКА: pg_dump завершился с ошибкой"
    rm -f "$FILE"
    exit 1
fi
echo "Бэкап создан: $FILE ($(du -h "$FILE" | cut -f1))"

# ---------------------------------------------------------------------------
# Хранение: удаляем копии старше RETENTION_DAYS
# ---------------------------------------------------------------------------
find "$BACKUP_DIR" -name "${DB_NAME}_*.dump" -mtime +$RETENTION_DAYS -delete
echo "Всего копий: $(ls -1 "$BACKUP_DIR" | grep -c "^${DB_NAME}_") (хранение ${RETENTION_DAYS} дн.)"
