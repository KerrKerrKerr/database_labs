#!/usr/bin/env bash
# ============================================================================
# РАБОТА 4. ДЕМО «Библиотека»:
#   1) пересоздать БД library (структура + данные + процедуры)
#   2) показать данные (книги, читатели, статусы экземпляров)
#   3) выполнить процедуру 1 (курсор по книгам -> стоимость фонда)
#   4) выполнить процедуру 2 (курсор по читателям -> штрафы/отчёт)
#   5) показать глобальный (сессионный) курсор
# ============================================================================
set -e
H=127.0.0.1
export PGPASSWORD=hospital2026
PSQL="psql -h $H -U postgres -d library"

echo "########## 1. Создание БД library ##########"
/home/ker/bd_project/work4_library/setup_work4.sh

echo ""
echo "########## 2. Данные ##########"
$PSQL -c "SELECT b.id, b.title, b.author, p.name AS издательство, b.price
         FROM books b JOIN publishers p ON p.id=b.publisher_id ORDER BY b.id;"
$PSQL -c "SELECT id, full_name, registration_date FROM readers ORDER BY id;"
$PSQL -c "SELECT
            COUNT(*) AS всего_экземпляров,
            COUNT(*) FILTER (WHERE reader_id IS NULL) AS свободных,
            COUNT(*) FILTER (WHERE reader_id IS NOT NULL AND return_date IS NULL) AS выдано,
            COUNT(*) FILTER (WHERE return_date IS NOT NULL) AS возвращено,
            COUNT(*) FILTER (WHERE return_date IS NULL AND due_date < CURRENT_DATE) AS просрочено
         FROM book_copies WHERE active=1;"

echo ""
echo "########## 3. Процедура 1: курсор по книгам, итоговая стоимость фонда ##########"
$PSQL -c "CALL pr_fund_value();"
$PSQL -c "SELECT * FROM fund_report ORDER BY book_id;"

echo ""
echo "########## 4. Процедура 2: курсор по читателям, стоимость книг и штрафы ##########"
echo "--- ставка по умолчанию 5 руб./день ---"
$PSQL -c "CALL pr_reader_debts_report();"
$PSQL -c "SELECT * FROM reader_debts_report ORDER BY reader_id;"
echo "--- та же процедура со ставкой 10 руб./день ---"
$PSQL -c "CALL pr_reader_debts_report(10);"
$PSQL -c "SELECT reader_name, overdue_days, fine FROM reader_debts_report
         WHERE overdue_days > 0 OR reader_id=0 ORDER BY reader_id;"

echo ""
echo "########## 5. Глобальный (сессионный) курсор — аналог MS SQL CURSOR GLOBAL ##########"
$PSQL <<'SQL'
BEGIN;
DECLARE cur_global CURSOR FOR
    SELECT id, title, price FROM books ORDER BY id;
FETCH 3 FROM cur_global;           -- первые 3 строки
FETCH NEXT FROM cur_global;        -- следующая (4-я)
FETCH ABSOLUTE 8 FROM cur_global;  -- прыжок на 8-ю строку
FETCH 2 FROM cur_global;           -- следующие 2 (9-я, 10-я)
CLOSE cur_global;
COMMIT;
SQL

echo ""
echo "ДЕМО РАБОТЫ 4 ЗАВЕРШЕНО."
