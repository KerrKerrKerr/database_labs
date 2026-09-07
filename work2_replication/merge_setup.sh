#!/usr/bin/env bash
# ============================================================================
# РАБОТА 2. ЗАДАНИЕ 2. НАСТРОЙКА СЛИЯНИЯ:
#   3 тестовые БД (merge_src1/2/3) + общая БД (merge_common).
# В каждую тестовую БД можно добавлять/модифицировать/удалять данные.
# ============================================================================
set -eu

PG_HOST="${PG_HOST:-127.0.0.1}"
PG_PORT="${PG_PORT:-5432}"
PG_USER="${PG_USER:-postgres}"
PG_PASSWORD="${PG_PASSWORD:-hospital2026}"
DIR="$(cd "$(dirname "$0")" && pwd)"

psqlm() { PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$1" -v ON_ERROR_STOP=1 -q "$@"; }

mkdb() {
    local DB="$1"
    PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -v ON_ERROR_STOP=1 -q -c \
        "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='$DB' AND pid<>pg_backend_pid();" >/dev/null
    PGPASSWORD="$PG_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d postgres -c "DROP DATABASE IF EXISTS $DB;" >/dev/null
    PGPASSWORD="$PG_PASSWORD" createdb -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" "$DB"
    psqlm "$DB" -f "$DIR/merge_structure.sql"
    echo "   $DB: готова (products + rep_changes)"
}

for DB in merge_src1 merge_src2 merge_src3 merge_common; do
    echo "== Создание $DB"
    mkdb "$DB"
done

# в общей БД — журнал слияния (откуда и до какого изменения принято по каждому источнику)
psqlm merge_common -c "CREATE TABLE IF NOT EXISTS merge_log (
    src_db VARCHAR(20) PRIMARY KEY, last_change_id BIGINT NOT NULL DEFAULT 0);"

# Начальные данные: каждая тестовая БД «своих» товаров
psqlm merge_src1 -c "
INSERT INTO products (id, product, price, city) VALUES
(1, 'Клавиатура механическая', 3500.00, 'Москва'),
(2, 'Мышь беспроводная',        1200.00, 'Москва'),
(3, 'Монитор 27\"',             18000.00, 'Москва');"
psqlm merge_src2 -c "
INSERT INTO products (id, product, price, city) VALUES
(4, 'Ноутбук 15\"',             85000.00, 'Санкт-Петербург'),
(5, 'Веб-камера',                2500.00, 'Санкт-Петербург'),
(6, 'Колонки портативные',       4000.00, 'Санкт-Петербург');"
psqlm merge_src3 -c "
INSERT INTO products (id, product, price, city) VALUES
(7, 'Смартфон 128GB',           32000.00, 'Казань'),
(8, 'Планшет 10\"',             22000.00, 'Казань'),
(9, 'Наушники TWS',              5500.00, 'Казань');"
echo "Готово: 3 тестовые БД с начальными товарами + merge_common"
