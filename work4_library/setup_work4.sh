#!/usr/bin/env bash
# ============================================================================
# РАБОТА 4. Создание БД «library» с нуля: структура + данные + процедуры
# ============================================================================
set -eu
H=127.0.0.1
PSQL="psql -h $H -U postgres -v ON_ERROR_STOP=1 -q"
export PGPASSWORD=hospital2026

echo "== Пересоздаю БД library =="
$PSQL -d postgres -c "DROP DATABASE IF EXISTS library;"
$PSQL -d postgres -c "CREATE DATABASE library;"

echo "== 01_structure.sql =="
$PSQL -d library -f /home/ker/bd_project/work4_library/01_structure.sql
echo "== 02_test_data.sql =="
$PSQL -d library -f /home/ker/bd_project/work4_library/02_test_data.sql
echo "== 03_cursor_procedures.sql =="
$PSQL -d library -f /home/ker/bd_project/work4_library/03_cursor_procedures.sql

echo ""
echo "== Контроль: количество строк =="
$PSQL -d library -c "
SELECT 'publishers' t, COUNT(*) FROM publishers
UNION ALL SELECT 'genres',      COUNT(*) FROM genres
UNION ALL SELECT 'books',       COUNT(*) FROM books
UNION ALL SELECT 'book_genres', COUNT(*) FROM book_genres
UNION ALL SELECT 'readers',     COUNT(*) FROM readers
UNION ALL SELECT 'book_copies', COUNT(*) FROM book_copies
ORDER BY t;"
echo "Готово: БД library создана."
