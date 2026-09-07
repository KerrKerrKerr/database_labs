#!/usr/bin/env bash
# РАБОТА 2. ВАРИАНТ 2: агент репликации АВТОМАТИЧЕСКИ ПО РАСПИСАНИЮ
# (каждые 3 минуты — в пределах требуемых 3-5 минут).
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"

CRON_LINE="*/3 * * * * $DIR/run_replication.sh >> $DIR/replication_cron.log 2>&1"

( crontab -l 2>/dev/null | grep -vF "$DIR/run_replication.sh" ; echo "$CRON_LINE" ) | crontab -
echo "Установлено расписание репликации (каждые 3 минуты):"
crontab -l | grep "$DIR/run_replication.sh"
echo ""
echo "Ручной запуск: $DIR/run_replication.sh"
