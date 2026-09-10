-- ============================================================================
-- РАБОТА 4. БД «Библиотека» — СТРУКТУРА
-- Таблицы: publishers, genres, books, book_genres, readers, book_copies
-- Стилистика как в Работе 1: латиница snake_case, PK IDENTITY, active (1/0)
-- ============================================================================
SET client_encoding = 'UTF8';

-- Издательства
CREATE TABLE publishers (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        TEXT        NOT NULL UNIQUE,
    country     TEXT,
    active      SMALLINT    NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- Жанры
CREATE TABLE genres (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        TEXT        NOT NULL UNIQUE,
    active      SMALLINT    NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- Книги (цена за экземпляр)
CREATE TABLE books (
    id            INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title         TEXT         NOT NULL,
    author        TEXT         NOT NULL,
    publisher_id  INT          REFERENCES publishers(id),
    publish_year  INT          CHECK (publish_year BETWEEN 1450 AND 2100),
    pages         INT          CHECK (pages > 0),
    price         NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    active        SMALLINT     NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- Книги × жанры (m:n)
CREATE TABLE book_genres (
    book_id     INT NOT NULL REFERENCES books(id),
    genre_id    INT NOT NULL REFERENCES genres(id),
    PRIMARY KEY (book_id, genre_id)
);

-- Читатели
CREATE TABLE readers (
    id                 INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name          TEXT NOT NULL,
    phone              TEXT,
    registration_date  DATE NOT NULL DEFAULT CURRENT_DATE,
    active             SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1))
);

-- Экземпляры книг (физические копии в библиотеке)
--   reader_id IS NULL            -> экземпляр свободен (в фонде)
--   reader_id + return_date NULL -> выдан читателю (активная выдача)
--   reader_id + return_date      -> возвращён (история выдачи)
CREATE TABLE book_copies (
    id           INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    book_id      INT  NOT NULL REFERENCES books(id),
    reader_id    INT  REFERENCES readers(id),
    issue_date   DATE,
    due_date     DATE,                 -- срок возврата
    return_date  DATE,
    active       SMALLINT NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
    CHECK (return_date IS NULL OR (issue_date IS NOT NULL AND issue_date <= return_date)),
    CHECK (due_date IS NULL OR due_date > issue_date)
);

-- Индексы под запросы курсоров
CREATE INDEX idx_copies_book   ON book_copies(book_id);
CREATE INDEX idx_copies_reader ON book_copies(reader_id);
CREATE INDEX idx_books_pub     ON books(publisher_id);

COMMENT ON TABLE  book_copies IS 'Экземпляры: reader_id NULL = свободен, return_date NULL = выдан';
COMMENT ON COLUMN books.price IS 'Цена одного экземпляра, руб.';
