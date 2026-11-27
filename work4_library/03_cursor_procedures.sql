-- =====================================================================
--  Работа 4.  БД «Библиотека» (учебная, по варианту biblioteka.txt)
--  03_cursor_procedures.sql — ДВА КУРСОРА (задание 1 и задание 2)
-- ---------------------------------------------------------------------
--  PostgreSQL 16.
--
--  ВАЖНО про «глобальный» курсор и @@FETCH_STATUS:
--  В MS SQL Server курсор, объявленный как GLOBAL, видно во всех
--  процедурах сессии, а продвижение по нему проверяют по переменной
--  @@FETCH_STATUS (0 — строка получена, -1 — конец, -2 — строка
--  удалена/исчезла).  В PostgreSQL:
--    * аналог «глобального» курсора — курсор уровня сессии,
--      объявленный командой DECLARE ... CURSOR ВНЕ блока
--      DO/BEGIN (курсор, объявленный внутри процедуры, — локальный,
--      он же «локальный» в терминах MS SQL);
--    * вместо @@FETCH_STATUS используется булево FOUND
--      (FALSE после FETCH, который ничего не вернул).  FOUND
--      появляется/обновляется только ПОСЛЕ первого FETCH — ровно
--      как и предупреждает задание про @@FETCH_STATUS;
--    * CLOSE ... + DEALLOCATE ... — аналог пары
--      CLOSE CURSOR + DEALLOCATE CURSOR.
--
--  Процедуры ниже — «желательный» вариант из задания:
--  вся логика курсора спрятана в процедуре, пользователь вызывает
--  CALL pr_..._report();  результат процедура печатает через RAISE.
-- =====================================================================


-- =====================================================================
--  ЗАДАНИЕ 1.
--  Курсор содержит список названий ВСЕХ книг библиотеки.
--  При перемещении по курсору для каждой книги считаются и выводятся:
--    - общее количество экземпляров этой книги в библиотеке,
--    - количество свободных экземпляров книги в данный момент.
--  В конце — ИТОГО: общее количество книг в библиотеке
--  (разных наименований) и общее количество экземпляров (свободных).
--  Курсор закрывается и уничтожается.
-- =====================================================================

CREATE OR REPLACE PROCEDURE pr_library_cursor_report()
LANGUAGE plpgsql
AS $$
DECLARE
    -- Курсор: список названий всех книг (по одной строке на книгу).
    -- КУРСОР НЕ ГЛОБАЛЬНЫЙ, а сессионный: он объявлен здесь, внутри
    -- процедуры, и живёт только в её сессии — это и есть аналог
    -- «глобального» курсора MS SQL (DECLARE ... CURSOR верхнего
    -- уровня, без LOCAL/STATIC).  Сессионный курсор требует, чтобы
    -- процедура выполнялась в блоке транзакции — psql/CALL это
    -- делает автоматически (проверено: CALL работает и в autocommit).
    cur_books CURSOR FOR
        SELECT "Название_книги"
        FROM   "Книги"
        ORDER BY "ISBN";

    v_title      varchar(100);   -- название книги из курсора
    v_total      integer;        -- всего экземпляров этой книги
    v_free       integer;        -- свободных экземпляров этой книги
    v_cnt        integer := 0;   -- сколько книг просмотрели
    v_sum_total  integer := 0;   -- ИТОГО экземпляров
    v_sum_free   integer := 0;   -- ИТОГО свободных
BEGIN
    RAISE NOTICE '=== ЗАДАНИЕ 1: курсор по названиям всех книг ===';
    RAISE NOTICE '%|%|%', rpad('Название книги', 34), rpad('Всего', 7), 'Свободно';

    OPEN cur_books;

    -- Схема «fetch → EXIT WHEN NOT FOUND» (в PostgreSQL EXIT WHEN
    -- работает только внутри цикла, поэтому первый FETCH выполняем
    -- на первой же итерации).  FOUND появляется только ПОСЛЕ первого
    -- FETCH — ровно как @@FETCH_STATUS в MS SQL.
    LOOP
        FETCH cur_books INTO v_title;
        EXIT WHEN NOT FOUND;      -- FOUND = FALSE → конец курсора

        -- Количество экземпляров книги — стандартным SQL-запросом,
        -- результат в локальную переменную.
        SELECT COUNT(*)
        INTO   v_total
        FROM   "Экземпляр" e
        WHERE  e."ISBN" = (SELECT "ISBN" FROM "Книги"
                           WHERE "Название_книги" = v_title);

        -- Свободные экземпляры: "Присутствие" = TRUE (bit 1 в MS SQL).
        SELECT COUNT(*)
        INTO   v_free
        FROM   "Экземпляр" e
        WHERE  e."ISBN" = (SELECT "ISBN" FROM "Книги"
                           WHERE "Название_книги" = v_title)
          AND  e."Присутствие" = TRUE;

        v_cnt       := v_cnt + 1;
        v_sum_total := v_sum_total + v_total;
        v_sum_free  := v_sum_free  + v_free;

        RAISE NOTICE '%|%|%',
            rpad(v_title, 34),
            rpad(v_total::text, 7),
            v_free::text;

    END LOOP;

    -- ИТОГО
    RAISE NOTICE '---';
    RAISE NOTICE 'ИТОГО: % названий книг, % экземпляров, % свободно',
        v_cnt, v_sum_total, v_sum_free;

    -- Закрыть курсор и уничтожить его.
    CLOSE cur_books;
    -- DEALLOCATE в PostgreSQL не нужен: курсор, объявленный в блоке
    -- DO/процедуры, уничтожается автоматически при выходе из блока
    -- (CLOSE для него — no-op).  Компонент «уничтожить» из задания
    -- выполняет именно CLOSE + выход из блока; DEALLOCATE оставлен
    -- как явный аналог MS SQL и защищён проверкой существования.
    IF EXISTS (SELECT 1 FROM pg_prepared_statements WHERE name = 'cur_books') THEN
        EXECUTE 'DEALLOCATE cur_books';
    END IF;
END;
$$;


-- =====================================================================
--  ЗАДАНИЕ 2.
--  Курсор выводит список читателей и информацию о книгах.
--  При перемещении по курсору для каждого читателя выводится
--  количество книг, находящихся на руках, с указанием общей их
--  стоимости.  В конце — итоговая стоимость всех взятых книг.
-- =====================================================================

CREATE OR REPLACE PROCEDURE pr_reader_books_report()
LANGUAGE plpgsql
AS $$
DECLARE
    -- Курсор: список читателей и информация о книгах, которые у них
    -- на руках (одна строка на пару «читатель + книга»).
    -- Читатели без книг на руках тоже попадают в курсор (LEFT JOIN),
    -- чтобы отчёт был полным.
    cur_readers CURSOR FOR
        SELECT ch."Номер_чит_билета",
               ch."ФИО",
               k."ISBN",
               k."Название_книги",
               k."Стоимость"
        FROM   "Читатели" ch
        LEFT JOIN "Экземпляр" e
               ON e."Номер_чит_билета" = ch."Номер_чит_билета"
              AND e."Присутствие" = FALSE          -- книга на руках
        LEFT JOIN "Книги" k
               ON k."ISBN" = e."ISBN"
        ORDER BY ch."Номер_чит_билета", k."ISBN";

    v_ticket  integer;
    v_fio     varchar(50);
    v_isbn    integer;
    v_title   varchar(100);
    v_price   integer;
    v_cur_ticket integer;         -- номер билета текущего читателя
    v_cnt     integer := 0;       -- книг на руках у текущего читателя
    v_sum     integer := 0;       -- стоимость книг текущего читателя
    v_readers integer := 0;       -- читателей в отчёте
    v_total_cnt  integer := 0;    -- ИТОГО книг на руках
    v_total_sum  integer := 0;    -- ИТОГО стоимость всех взятых книг
BEGIN
    RAISE NOTICE '=== ЗАДАНИЕ 2: курсор «читатели + книги» ===';

    OPEN cur_readers;

    LOOP
        FETCH cur_readers INTO v_ticket, v_fio, v_isbn, v_title, v_price;
        EXIT WHEN NOT FOUND;          -- FOUND = FALSE → конец курсора

        IF v_readers = 0 OR v_ticket <> v_cur_ticket THEN
            -- Закрываем итог ПРЕДЫДУЩЕГО читателя (для первого — пропуск)
            IF v_readers > 0 THEN
                RAISE NOTICE '   книг на руках: %; общая стоимость: % руб.',
                    v_cnt, v_sum;
                v_total_cnt := v_total_cnt + v_cnt;
                v_total_sum := v_total_sum + v_sum;
            END IF;

            v_cur_ticket := v_ticket;
            v_cnt := 0;
            v_sum := 0;
            v_readers := v_readers + 1;
            RAISE NOTICE 'Читатель % (билет %)', v_fio, v_cur_ticket;
        END IF;

        IF v_isbn IS NULL THEN
            RAISE NOTICE '   книг на руках нет';
        ELSE
            v_cnt := v_cnt + 1;
            v_sum := v_sum + COALESCE(v_price, 0);
            RAISE NOTICE '   % (ISBN %, % руб.)', v_title, v_isbn, v_price;
        END IF;
    END LOOP;

    -- Итог по последнему читателю
    IF v_readers > 0 THEN
        IF v_cnt = 0 THEN
            RAISE NOTICE '   книг на руках: 0; общая стоимость: 0 руб.';
        ELSE
            RAISE NOTICE '   книг на руках: %; общая стоимость: % руб.',
                v_cnt, v_sum;
        END IF;
        v_total_cnt := v_total_cnt + v_cnt;
        v_total_sum := v_total_sum + v_sum;
    END IF;

    RAISE NOTICE '---';
    IF v_readers = 0 THEN
        RAISE NOTICE 'Читателей в библиотеке нет.';
    ELSE
        RAISE NOTICE 'ИТОГО: читателей %, книг на руках %, стоимость % руб.',
            v_readers, v_total_cnt, v_total_sum;
    END IF;

    CLOSE cur_readers;
    IF EXISTS (SELECT 1 FROM pg_prepared_statements WHERE name = 'cur_readers') THEN
        EXECUTE 'DEALLOCATE cur_readers';
    END IF;
END;
$$;


-- Глобальный (сессионный) курсор верхнего уровня — демонстрация
-- того, что в PostgreSQL курсор, объявленный вне процедуры, виден
-- во всей сессии (аналог GLOBAL CURSOR в MS SQL).  Объявление
-- работает только внутри транзакционного блока.
--
--   BEGIN;
--   DECLARE cur_titles CURSOR FOR SELECT "Название_книги" FROM "Книги" ORDER BY "ISBN";
--   FETCH cur_titles;      -- первая строка + FOUND
--   FETCH NEXT FROM cur_titles;
--   MOVE ABSOLUTE 8 FROM cur_titles;
--   FETCH cur_titles;      -- 9-я книга
--   CLOSE cur_titles;      -- аналог CLOSE GLOBAL CURSOR
--   DEALLOCATE cur_titles; -- аналог DEALLOCATE
--   COMMIT;