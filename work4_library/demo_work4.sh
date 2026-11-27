#!/usr/bin/env bash
# =============================================================================
#  Работа 4.  БД «Библиотека» (учебная, по варианту biblioteka.txt)
#  demo_work4.sh — демонстрация работы 4 (все 4 шага).
# -----------------------------------------------------------------------------
#  Шаги:
#    1. 00_checks.sql — контрольные SELECT (числа по таблицам, экземпляры
#       всего/на руках/свободно, книги по экземплярам, читатели со
#       стоимостью, ИТОГО стоимость);
#    2. CALL pr_library_cursor_report();  — ЗАДАНИЕ 1 (курсор по названиям
#       всех книг: всего экземпляров и свободно, в конце ИТОГО);
#    3. CALL pr_reader_books_report();    — ЗАДАНИЕ 2 (курсор «читатели +
#       книги»: книг на руках и стоимость, в конце итоговая стоимость);
#    4. Демонстрация «глобального» (сессионного) курсора верхнего уровня —
#       ровно как в задании: отдельный psql-скрипт в BEGIN...COMMIT
#       (DECLARE ... CURSOR, FETCH, FETCH NEXT, MOVE ABSOLUTE 8, FETCH,
#       FETCH RELATIVE -1, CLOSE, DEALLOCATE).
#
#  Использование:
#     ./demo_work4.sh [имя_БД]         (по умолчанию library)
#
#  Пример:
#     PGPASSWORD=hospital2026 ./demo_work4.sh library
#
#  Предварительно БД должна быть создана: ./setup_work4.sh [имя_БД]
#  Кодировка UTF-8, без BOM.
# =============================================================================

set -euo pipefail

# --- Имя БД: первый аргумент, по умолчанию library --------------------------
DB="${1:-library}"

# --- Каталог скриптов (там, где лежит сам demo_work4.sh) --------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Параметры подключения (пароль можно переопределить в окружении) --------
export PGPASSWORD="${PGPASSWORD:-hospital2026}"
PGHOST_ADDR="127.0.0.1"
PGUSER_NAME="postgres"

# Обёртка над psql: -v ON_ERROR_STOP=1 — любая ошибка SQL прерывает скрипт.
psql_run() {
    psql -h "$PGHOST_ADDR" -U "$PGUSER_NAME" -v ON_ERROR_STOP=1 "$@"
}

echo "==================================================================="
echo "  Работа 4.  Демо.  БД: ${DB}"
echo "==================================================================="

# --- Шаг 1. Контрольные числа ----------------------------------------------
echo
echo "### Шаг 1. Контрольные SELECT (00_checks.sql)"
echo
psql_run -d "$DB" -f "$SCRIPT_DIR/00_checks.sql"

# --- Шаг 2. Задание 1: курсор по названиям всех книг ------------------------
echo
echo "### Шаг 2. ЗАДАНИЕ 1 — процедура pr_library_cursor_report()"
echo "### Курсор по названиям ВСЕХ книг: для каждой книги общее число"
echo "### экземпляров и число свободных; в конце — ИТОГО по библиотеке."
echo
psql_run -d "$DB" -c "CALL pr_library_cursor_report();"

# --- Шаг 3. Задание 2: курсор «читатели + книги» ----------------------------
echo
echo "### Шаг 3. ЗАДАНИЕ 2 — процедура pr_reader_books_report()"
echo "### Курсор «читатели + книги»: для каждого читателя число книг на руках"
echo "### и общая их стоимость; в конце — итоговая стоимость всех взятых книг."
echo
psql_run -d "$DB" -c "CALL pr_reader_books_report();"

# --- Шаг 4. «Глобальный» (сессионный) курсор верхнего уровня ----------------
# Курсор, объявленный ВНЕ блока DO/процедуры, — сессионный: он виден во всей
# сессии (аналог GLOBAL CURSOR в MS SQL).  Объявление работает только внутри
# транзакционного блока, поэтому весь шаг — в BEGIN...COMMIT.
echo
echo "### Шаг 4. «Глобальный» (сессионный) курсор верхнего уровня"
echo "### BEGIN; DECLARE cur_titles CURSOR FOR ...; FETCH; FETCH NEXT;"
echo "### MOVE ABSOLUTE 8; FETCH; FETCH RELATIVE -1; CLOSE; DEALLOCATE; COMMIT;"
echo
echo "--- Для наглядности: список книг с номерами строк (по ISBN) ---"
psql_run -d "$DB" -c "SELECT ROW_NUMBER() OVER (ORDER BY \"ISBN\") AS \"№\",
                               \"ISBN\", \"Название_книги\"
                        FROM \"Книги\" ORDER BY \"ISBN\";"

echo
echo "--- Курсор верхнего уровня (в блоке транзакции) ---"
psql_run -d "$DB" <<'SQL'
BEGIN;
-- Сессионный курсор верхнего уровня: аналог GLOBAL CURSOR.
DECLARE cur_titles CURSOR FOR SELECT "Название_книги" FROM "Книги" ORDER BY "ISBN";

-- Первая строка. FOUND появляется/обновляется только ПОСЛЕ первого FETCH
-- (в MS SQL это @@FETCH_STATUS).
FETCH cur_titles;
SELECT 'после FETCH (1-я строка)' AS "Шаг";

-- Вторая строка.
FETCH NEXT FROM cur_titles;
SELECT 'после FETCH NEXT (2-я строка)' AS "Шаг";

-- Курсор встал ПОСЛЕ 8-й строки (MOVE ABSOLUTE n → следующий FETCH даст n+1).
MOVE ABSOLUTE 8 FROM cur_titles;
SELECT 'после MOVE ABSOLUTE 8 (курсор после 8-й строки)' AS "Шаг";

-- 9-я книга.
FETCH cur_titles;
SELECT 'после FETCH (9-я книга)' AS "Шаг";

-- Предыдущая строка (8-я книга).
FETCH RELATIVE -1 FROM cur_titles;
SELECT 'после FETCH RELATIVE -1 (8-я книга)' AS "Шаг";

-- Закрыть курсор и уничтожить его (аналог CLOSE + DEALLOCATE в MS SQL).
CLOSE cur_titles;
-- ВНИМАНИЕ: в PostgreSQL курсор, объявленный DECLARE ... CURSOR, — это НЕ
-- prepared statement, в pg_prepared_statements его нет, и прямой
-- DEALLOCATE cur_titles завершился бы ошибкой
-- («prepared statement "cur_titles" does not exist»).  Поэтому
-- уничтожение выполняется только если имя действительно есть в
-- pg_prepared_statements (в этой ситуации — «уничтожение» = CLOSE,
-- который уже сделан выше).
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_prepared_statements WHERE name = 'cur_titles') THEN
        EXECUTE 'DEALLOCATE cur_titles';
    END IF;
END $$;

COMMIT;
SQL

echo
echo "Демо завершено"