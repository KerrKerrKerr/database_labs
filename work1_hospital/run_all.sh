#!/usr/bin/env bash
# ============================================================================
# РАБОТА 1. ПОЛНАЯ РАЗВЁРТКА: структура + тестовые данные + роли + аудит +
#         soft delete + меры защиты.
# Запуск: ./run_all.sh
# ============================================================================
set -eu

PG_HOST="${PG_HOST:-127.0.0.1}"
PG_PORT="${PG_PORT:-5432}"
PG_USER="${PG_USER:-postgres}"
PG_PASSWORD="${PG_PASSWORD:-hospital2026}"
DB_NAME="hospital"
DIR="$(cd "$(dirname "$0")" && pwd)"

run_sql() {
    echo "==> $1"
    PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$1"
}

# 0. Чистое создание БД (пересоздание с нуля)
echo "==> Пересоздание БД $DB_NAME с нуля"
PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -c \
    "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='$DB_NAME' AND pid <> pg_backend_pid();" >/dev/null
PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -c \
    "DROP DATABASE IF EXISTS $DB_NAME;"
PGPASSWORD="$PG_PASSWORD" createdb -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" "$DB_NAME"

# 1-6. Скрипты по порядку
run_sql "$DIR/01_structure.sql"
run_sql "$DIR/02_test_data.sql"
run_sql "$DIR/03_auth_roles.sql"
run_sql "$DIR/04_audit.sql"
run_sql "$DIR/05_soft_delete.sql"
run_sql "$DIR/06_security_measures.sql"
run_sql "$DIR/07_rls_write_access.sql"

# 7. Итоговая сводка
echo ""
echo "================ ИТОГ ================"
PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$DB_NAME" -c "
SELECT 'doctors' t, count(*) FROM doctors
UNION ALL SELECT 'staff', count(*) FROM staff
UNION ALL SELECT 'patients', count(*) FROM patients
UNION ALL SELECT 'diseases', count(*) FROM diseases
UNION ALL SELECT 'patient_diagnoses', count(*) FROM patient_diagnoses
UNION ALL SELECT 'rooms', count(*) FROM rooms
UNION ALL SELECT 'patient_stays', count(*) FROM patient_stays
UNION ALL SELECT 'work_schedule', count(*) FROM work_schedule
UNION ALL SELECT 'users', count(*) FROM users
UNION ALL SELECT 'audit_log (уже)', count(*) FROM audit_log
ORDER BY 1;"
