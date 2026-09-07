#!/usr/bin/env bash
# Установка еженедельного... ежедневного расписания бэкапа (03:00)
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"

CRON_LINE="0 3 * * * $DIR/07_backup.sh hospital >> $DIR/backup_cron.log 2>&1"

# добавляем строку, если её ещё нет
( crontab -l 2>/dev/null | grep -vF "$DIR/07_backup.sh" ; echo "$CRON_LINE" ) | crontab -
echo "Установлено расписание бэкапа:"
crontab -l | grep "$DIR/07_backup.sh"
echo ""
echo "Ручной запуск теперь: $DIR/07_backup.sh hospital"
