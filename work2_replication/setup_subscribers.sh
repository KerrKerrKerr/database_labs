#!/usr/bin/env bash
# ============================================================================
# РАБОТА 2. НАСТРОЙКА ПОДПИСЧИКОВ РЕПЛИКАЦИИ.
# Создаёт hospital_sub1 и hospital_sub2 на том же сервере:
#   1) структура = структуре основной БД (01_structure.sql);
#   2) начальный снимок данных (копия текущих данных основной БД).
# На основную БД ставится журнал репликации (01_replication_structure.sql).
# ============================================================================
set -eu

PG_HOST="${PG_HOST:-127.0.0.1}"
PG_PORT="${PG_PORT:-5432}"
PG_USER="${PG_USER:-postgres}"
PG_PASSWORD="${PG_PASSWORD:-hospital2026}"
MAIN="hospital"
DIR="$(cd "$(dirname "$0")" && pwd)"
STRUCTURE="$DIR/../work1_hospital/01_structure.sql"

psqlm() { PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$1" -v ON_ERROR_STOP=1 -q "$@"; }

echo "== 1. Журнал репликации + триггеры на основной БД $MAIN"
psqlm "$MAIN" -f "$DIR/01_replication_structure.sql"

for SUB in hospital_sub1 hospital_sub2; do
    echo "== 2. Подписчик $SUB: пересоздание"
    PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -v ON_ERROR_STOP=1 -q -c \
        "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='$SUB' AND pid<>pg_backend_pid();" >/dev/null
    PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -c "DROP DATABASE IF EXISTS $SUB;" >/dev/null
    PGPASSWORD="$PG_PASSWORD" createdb -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" "$SUB"

    echo "== 3. $SUB: структура"
    psqlm "$SUB" -f "$STRUCTURE"

    echo "== 4. $SUB: начальный снимок данных"
    for T in departments specializations doctors staff patients diseases \
             patient_diagnoses rooms patient_stays work_schedule users; do
        PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$MAIN" -tA -q -c \
            "COPY (SELECT * FROM $T) TO STDOUT" | \
        PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$SUB" -q -c \
            "COPY $T FROM STDIN"
        echo "   $T: $(PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -U "$PG_USER" -d "$SUB" -tA -c "SELECT count(*) FROM $T;") строк"
    done
done
echo "Готово: подписчики $MAIN -> hospital_sub1, hospital_sub2"
