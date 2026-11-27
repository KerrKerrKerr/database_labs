-- =====================================================================
--  Работа 4.  БД «Библиотека» (учебная, по варианту biblioteka.txt)
--  00_checks.sql — контрольные SQL-запросы (стандартные SELECT, без
--  курсоров).  Ими проверяются числа, которые курсорные процедуры
--  из 03_cursor_procedures.sql должны вывести.
--
--  Запуск:  PGPASSWORD=hospital2026 psql -h 127.0.0.1 -U postgres \
--               -d library -f 00_checks.sql
-- =====================================================================

\pset pager off

\echo '--- 1. Количество строк в таблицах ---'
SELECT 'Авторы'          AS "Таблица", COUNT(*) AS "Строк" FROM "Авторы"
UNION ALL SELECT 'Каталог',        COUNT(*) FROM "Каталог"
UNION ALL SELECT 'Книги',          COUNT(*) FROM "Книги"
UNION ALL SELECT 'База',           COUNT(*) FROM "База"
UNION ALL SELECT 'Область_знаний', COUNT(*) FROM "Область_знаний"
UNION ALL SELECT 'Читатели',       COUNT(*) FROM "Читатели"
UNION ALL SELECT 'Экземпляр',      COUNT(*) FROM "Экземпляр"
ORDER BY 1;

\echo '--- 2. Экземпляры: всего / на руках / свободны ---'
SELECT COUNT(*)                                                   AS "Всего экземпляров",
       COUNT(*) FILTER (WHERE "Присутствие" = FALSE)              AS "На руках",
       COUNT(*) FILTER (WHERE "Присутствие" = TRUE)               AS "Свободно"
FROM   "Экземпляр";

\echo '--- 3. Книги, у которых есть экземпляры (по одной строке на книгу) ---'
SELECT k."ISBN",
       k."Название_книги",
       COUNT(e."Id_номер")                                       AS "Всего экземпляров",
       COUNT(e."Id_номер") FILTER (WHERE e."Присутствие" = TRUE)  AS "Свободно"
FROM   "Книги" k
LEFT JOIN "Экземпляр" e ON e."ISBN" = k."ISBN"
GROUP BY k."ISBN", k."Название_книги"
ORDER BY k."ISBN";

\echo '--- 4. Читатели и книги на руках (стоимость) ---'
SELECT ch."Номер_чит_билета",
       ch."ФИО",
       COUNT(k."ISBN")            AS "Книг на руках",
       COALESCE(SUM(k."Стоимость"), 0) AS "Стоимость, руб."
FROM   "Читатели" ch
LEFT JOIN "Экземпляр" e ON e."Номер_чит_билета" = ch."Номер_чит_билета"
                       AND e."Присутствие" = FALSE
LEFT JOIN "Книги" k     ON k."ISBN" = e."ISBN"
GROUP BY ch."Номер_чит_билета", ch."ФИО"
ORDER BY ch."Номер_чит_билета";

\echo '--- 5. ИТОГО стоимость всех книг на руках ---'
SELECT COUNT(*)                                   AS "Книг на руках",
       COALESCE(SUM(k."Стоимость"), 0)            AS "Общая стоимость, руб."
FROM   "Экземпляр" e
JOIN   "Книги" k ON k."ISBN" = e."ISBN"
WHERE  e."Присутствие" = FALSE;