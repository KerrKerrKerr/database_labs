-- ============================================================================
-- РАБОТА 4. ДВЕ ХРАНИМЫЕ ПРОЦЕДУРЫ С КУРСОРАМИ
--
-- Процедура 1: pr_fund_value()
--   Курсор по книгам: для каждой книги считаем количество экземпляров
--   (всего / свободных / выданных) и стоимость; накапливаем ИТОГО по фонду.
--   Результат — таблица-отчёт fund_report (по книгам + строка ИТОГО).
--
-- Процедура 2: pr_reader_debts_report(p_rate)
--   Курсор по читателям: для каждого считаем число выданных книг, их
--   стоимость, просроченные и штраф (p_rate руб./день просрочки).
--   Результат — таблица-отчёт reader_debts_report (по читателям + ИТОГО).
--
-- Соответствие MS SQL -> PostgreSQL:
--   DECLARE @c CURSOR GLOBAL FOR ...  ->  DECLARE c CURSOR FOR ...  (в PL/pgSQL
--   курсор процедуры локальный; сессионный «глобальный» — DECLARE на верхнем
--   уровне SQL, см. demo_work4.sh)
--   FETCH NEXT FROM @c INTO @v        ->  FETCH c INTO rec
--   WHILE @@FETCH_STATUS = 0          ->  LOOP ... FETCH; EXIT WHEN NOT FOUND
--   (в PostgreSQL статус последней FETCH хранится в переменной FOUND)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- ПРОЦЕДУРА 1. Итоговая стоимость библиотечного фонда (курсор по книгам)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_fund_value()
LANGUAGE plpgsql
AS $$
DECLARE
    cur_books CURSOR FOR
        SELECT b.id            AS book_id,
               b.title,
               b.price,
               COUNT(c.id)                                   AS copies_total,
               COUNT(c.id) FILTER (WHERE c.reader_id IS NULL) AS copies_free,
               COUNT(c.id) FILTER (WHERE c.reader_id IS NOT NULL
                                        AND c.return_date IS NULL) AS copies_out
        FROM books b
        LEFT JOIN book_copies c ON c.book_id = b.id AND c.active = 1
        WHERE b.active = 1
        GROUP BY b.id, b.title, b.price
        ORDER BY b.id;

    r_book          RECORD;
    v_book_value    NUMERIC(14,2);
    v_total_copies  INT           := 0;
    v_total_value   NUMERIC(14,2) := 0;
BEGIN
    -- Отчёт заново
    DROP TABLE IF EXISTS fund_report;
    CREATE TABLE fund_report (
        book_id        INT,
        title          TEXT,
        copies_total   INT,
        copies_free    INT,
        copies_out     INT,
        price          NUMERIC(10,2),
        book_value     NUMERIC(14,2)
    );

    OPEN cur_books;
    LOOP
        FETCH cur_books INTO r_book;
        EXIT WHEN NOT FOUND;              -- аналог @@FETCH_STATUS <> 0

        v_book_value   := r_book.copies_total * r_book.price;
        v_total_copies := v_total_copies + r_book.copies_total;
        v_total_value  := v_total_value  + v_book_value;

        INSERT INTO fund_report
            (book_id, title, copies_total, copies_free, copies_out, price, book_value)
        VALUES
            (r_book.book_id, r_book.title, r_book.copies_total, r_book.copies_free,
             r_book.copies_out, r_book.price, v_book_value);
    END LOOP;
    CLOSE cur_books;

    -- Строка ИТОГО
    INSERT INTO fund_report
        (book_id, title, copies_total, copies_free, copies_out, price, book_value)
    VALUES
        (0, 'ИТОГО', v_total_copies, NULL, NULL, NULL, v_total_value);

    RAISE NOTICE 'Фонд: книг=%, экземпляров=%, стоимость=% руб.',
        (SELECT COUNT(*) FROM books WHERE active=1), v_total_copies, v_total_value;
END;
$$;

-- ----------------------------------------------------------------------------
-- ПРОЦЕДУРА 2. Отчёт по читателям: выданные книги, стоимость, просрочка,
--             штраф (курсор по читателям)
-- p_rate — стоимость одного дня просрочки в рублях (по умолчанию 5)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_reader_debts_report(p_rate NUMERIC(10,2) DEFAULT 5)
LANGUAGE plpgsql
AS $$
DECLARE
    cur_readers CURSOR FOR
        SELECT id, full_name
        FROM readers
        WHERE active = 1
        ORDER BY id;

    r_reader    RECORD;
    v_books     INT;
    v_cost      NUMERIC(14,2);
    v_overdue   INT;
    v_over_days INT;
    v_fine      NUMERIC(14,2);
    v_t_books   INT           := 0;
    v_t_cost    NUMERIC(14,2) := 0;
    v_t_over    INT           := 0;
    v_t_fine    NUMERIC(14,2) := 0;
BEGIN
    DROP TABLE IF EXISTS reader_debts_report;
    CREATE TABLE reader_debts_report (
        reader_id     INT,
        reader_name   TEXT,
        books_out     INT,
        books_cost    NUMERIC(14,2),
        overdue_books INT,
        overdue_days  INT,
        fine          NUMERIC(14,2)
    );

    OPEN cur_readers;
    LOOP
        FETCH cur_readers INTO r_reader;
        EXIT WHEN NOT FOUND;

        -- По текущему читателю (внутри-курсорный агрегирующий запрос):
        --   books_out    — сколько книг выдано сейчас (return_date IS NULL)
        --   books_cost   — общая стоимость выданных книг
        --   overdue_*    — просроченные (due_date < сегодня) и дни просрочки
        SELECT COUNT(*),
               COALESCE(SUM(b.price), 0),
               COUNT(*) FILTER (WHERE c.due_date < CURRENT_DATE),
               COALESCE(SUM(GREATEST(CURRENT_DATE - c.due_date, 0)), 0)
        INTO  v_books, v_cost, v_overdue, v_over_days
        FROM book_copies c
        JOIN books b ON b.id = c.book_id
        WHERE c.reader_id = r_reader.id
          AND c.active = 1
          AND c.return_date IS NULL;

        v_fine := v_over_days * p_rate;

        INSERT INTO reader_debts_report
            (reader_id, reader_name, books_out, books_cost, overdue_books, overdue_days, fine)
        VALUES
            (r_reader.id, r_reader.full_name, v_books, v_cost, v_overdue, v_over_days, v_fine);

        v_t_books := v_t_books + v_books;
        v_t_cost  := v_t_cost  + v_cost;
        v_t_over  := v_t_over  + v_overdue;
        v_t_fine  := v_t_fine  + v_fine;
    END LOOP;
    CLOSE cur_readers;

    INSERT INTO reader_debts_report
        (reader_id, reader_name, books_out, books_cost, overdue_books, overdue_days, fine)
    VALUES
        (0, 'ИТОГО', v_t_books, v_t_cost, v_t_over, NULL, v_t_fine);

    RAISE NOTICE 'Читатели с книгами: выдано=%, стоимость=% руб., просрочено=%, штрафы=% руб. (ставка % руб./день)',
        v_t_books, v_t_cost, v_t_over, v_t_fine, p_rate;
END;
$$;
