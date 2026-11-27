#!/usr/bin/env bash
# =============================================================================
#  Работа 4.  БД «Библиотека» (учебная, по варианту biblioteka.txt)
#  setup_work4.sh — пересоздание БД и применение всех скриптов работы.
# -----------------------------------------------------------------------------
#  Что делает скрипт:
#    1. DROP DATABASE IF EXISTS <db>; CREATE DATABASE <db>;   (идемпотентно —
#       повторный запуск пересоздаёт БД с нуля);
#    2. применяет по порядку:
#         01_structure.sql          — 7 таблиц с кириллическими именами;
#         02_test_data.sql          — 24 книги, 45 экземпляров, 12 читателей;
#         03_cursor_procedures.sql  — ДВЕ курсорные процедуры (задания 1 и 2);
#    3. выдаёт PUBLIC право EXECUTE на обе процедуры;
#    4. печатает «Готово: БД <db> создана».
#
#  Использование:
#     ./setup_work4.sh [имя_БД]        (по умолчанию library)
#
#  Пример:
#     PGPASSWORD=hospital2026 ./setup_work4.sh library
#
#  Скрипт НЕ трогает БД library, если имя передано другое (library_test).
#  Кодировка UTF-8, без BOM.
# =============================================================================

set -euo pipefail

# --- Имя БД: первый аргумент, по умолчанию library --------------------------
DB="${1:-library}"

# --- Каталог скриптов (там, где лежит сам setup_work4.sh) -------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Параметры подключения (пароль можно переопределить в окружении) --------
export PGPASSWORD="${PGPASSWORD:-hospital2026}"
PGHOST_ADDR="127.0.0.1"
PGUSER_NAME="postgres"

# Обёртка над psql: -v ON_ERROR_STOP=1 — любая ошибка SQL прерывает скрипт.
psql_run() {
    psql -h "$PGHOST_ADDR" -U "$PGUSER_NAME" -v ON_ERROR_STOP=1 "$@"
}

echo "=== Работа 4: создание БД «${DB}» ==="

# --- 1. Пересоздание БД -----------------------------------------------------
# DROP/CREATE DATABASE нельзя выполнять в блоке транзакции, поэтому psql -c
# (autocommit) — правильный способ.
echo "-- Удаляю прежнюю БД (если была) и создаю новую: ${DB}"
psql_run -d postgres -c "DROP DATABASE IF EXISTS \"$DB\";"
psql_run -d postgres -c "CREATE DATABASE \"$DB\";"

# --- 2. Применение скриптов работы по порядку -------------------------------
for f in 01_structure.sql 02_test_data.sql 03_cursor_procedures.sql; do
    if [[ ! -f "$SCRIPT_DIR/$f" ]]; then
        echo "ОШИБКА: не найден файл $SCRIPT_DIR/$f" >&2
        exit 1
    fi
    echo "-- Применяю $f"
    psql_run -d "$DB" -f "$SCRIPT_DIR/$f"
done

# --- 3. Права на процедуры --------------------------------------------------
# Обе процедуры должны быть доступны PUBLIC (в MS SQL это GRANT EXECUTE).
echo "-- Выдаю PUBLIC право EXECUTE на процедуры"
psql_run -d "$DB" -c "GRANT EXECUTE ON PROCEDURE pr_library_cursor_report(), pr_reader_books_report() TO PUBLIC;"

# --- 4. Итог ----------------------------------------------------------------
echo "Готово: БД ${DB} создана"