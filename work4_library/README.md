# РАБОТА 4. БД «Библиотека» + 2 хранимые процедуры с курсорами

**Задание:** создать БД «Библиотека», добавить несколько таблиц и данные,
создать две хранимые процедуры с курсорами (одна обходит строки и считает
итог, другая генерирует отчёт).

## Файлы

| Файл | Назначение |
|---|---|
| 01_structure.sql | структура: publishers, genres, books, book_genres, readers, book_copies |
| 02_test_data.sql | данные: 4 издательства, 4 жанра, 10 книг, 8 читателей, 30 экземпляров |
| 03_cursor_procedures.sql | **2 процедуры с курсорами** |
| setup_work4.sh | пересоздаёт БД `library` (структура → данные → процедуры) |
| demo_work4.sh | полное демо (создание + данные + обе процедуры + глобальный курсор) |

## Структура БД `library`

```
publishers(id, name, country, active)
genres(id, name, active)
books(id, title, author, publisher_id→, publish_year, pages, price, active)
book_genres(book_id→, genre_id→)            -- m:n
readers(id, full_name, phone, registration_date, active)
book_copies(id, book_id→, reader_id→, issue_date, due_date, return_date, active)
```

Стилизация как в Работе 1: латиница `snake_case`, PK `INT GENERATED ALWAYS AS
IDENTITY`, `active (1/0)`.

Семантика `book_copies` (экземпляр = физическая копия книги):
- `reader_id IS NULL` — **свободен** (в фонде);
- `reader_id` + `return_date IS NULL` — **выдан** читателю (активная выдача);
- `reader_id` + `return_date` — **возвращён** (история выдачи).

Данные: 30 экземпляров (по 3 на каждую книгу): **10 выдано, 3 возвращено,
17 свободно**; из выданных **4 просрочены** (10, 5, 30 и 5 дней).

## Процедура 1. `pr_fund_value()` — курсор по книгам, итоговая стоимость фонда

```sql
CALL pr_fund_value();
SELECT * FROM fund_report ORDER BY book_id;
```

- **Курсор `cur_books`** — по книгам (LEFT JOIN к экземплярам): для каждой книги
  считает `copies_total / copies_free / copies_out` (COUNT + FILTER).
- В цикле `LOOP ... FETCH ... EXIT WHEN NOT FOUND` накапливает:
  `book_value = copies_total * price`, **всего экземпляров**, **всего стоимость**.
- Результат — **таблица-отчёт `fund_report`** (по каждой книге + строка `ИТОГО`).

Результат: **10 книг, 30 экземпляров, стоимость фонда 20 640,00 руб.**
(проверено вручную: 3 × (550+620+590+1450+320+380+470+560+1250+690) = 20 640).

## Процедура 2. `pr_reader_debts_report(p_rate)` — курсор по читателям, отчёт

```sql
CALL pr_reader_debts_report();          -- ставка по умолчанию 5 руб./день
CALL pr_reader_debts_report(10);        -- та же логика, ставка 10 руб./день
SELECT * FROM reader_debts_report ORDER BY reader_id;
```

- **Курсор `cur_readers`** — по активным читателям.
- Для каждого (внутрикурсорный агрегирующий запрос): `books_out` (выдано сейчас,
  `return_date IS NULL`), `books_cost` (SUM цен выданных книг), `overdue_books`
  и `overdue_days` (`due_date < CURRENT_DATE`), `fine = overdue_days × p_rate`.
- Результат — **таблица-отчёт `reader_debts_report`** (по каждому читателю + `ИТОГО`).

Результат (ставка 5): выдано **10** книг, стоимость **6 880,00 руб.**,
просрочено **4**, штрафы **250,00 руб.** (Иванов 50, Петрова 25, Сидоров 150,
Смирнов 25). При ставке 10 штрафы удваиваются (500,00) — параметр работает.

## Соответствие MS SQL → PostgreSQL

| MS SQL | PostgreSQL (это решение) |
|---|---|
| `DECLARE @c CURSOR GLOBAL FOR SELECT ...` | в процедуре — `DECLARE c CURSOR FOR ...` (PL/pgSQL, локальный курсор); сессионный «глобальный» — `DECLARE ... CURSOR` на верхнем уровне (см. демо, §5) |
| `OPEN @c` | `OPEN c;` |
| `FETCH NEXT FROM @c INTO @v1, @v2` | `FETCH c INTO rec;` |
| `WHILE @@FETCH_STATUS = 0` | `LOOP ... FETCH c INTO rec; EXIT WHEN NOT FOUND;` — статус последней `FETCH` в переменной **`FOUND`** (аналог `@@FETCH_STATUS`) |
| `CLOSE @c; DEALLOCATE @c` | `CLOSE c;` (освобождение автоматическое) |

> В PostgreSQL «глобальный» (сессионный) курсор создаётся `DECLARE` на верхнем
> уровне SQL (не внутри функции) и живёт до `CLOSE`/конец сессии — это и есть
> аналог `CURSOR ... GLOBAL` из MS SQL. Внутри хранимых процедур стандартный
> курсор PL/pgSQL (локальный) — именно так курсоры обычно используют в PG.

## Проверка

```bash
./demo_work4.sh
```
- БД `library` пересоздана: publishers 4, genres 4, books 10, book_genres 16,
  readers 8, book_copies 30.
- Статусы: всего 30, свободных 17, выдано 10, возвращено 3, просрочено 4.
- `pr_fund_value()` → fund_report, ИТОГО 30 экз. / 20 640,00 руб.
- `pr_reader_debts_report()` → reader_debts_report, ИТОГО 10 книг / 6 880,00 руб. /
  штрафы 250,00 руб. (ставка 5) и 500,00 руб. (ставка 10).
- Глобальный курсор: `FETCH 3` (1–3), `FETCH NEXT` (4), `FETCH ABSOLUTE 8` (8),
  `FETCH 2` (9–10) — работает.
