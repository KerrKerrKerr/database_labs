-- ============================================================================
-- РАБОТА 4. БД «Библиотека» — ТЕСТОВЫЕ ДАННЫЕ
-- publishers 4, genres 4, books 10, book_genres 16, readers 8, book_copies 30
-- (10 активных выдач, 3 возвращённые, 17 свободных)
-- Явные id + setval в конце (секвенции — ловушка Работы 2)
-- ============================================================================
BEGIN;

-- Издательства
INSERT INTO publishers (id, name, country) OVERRIDING SYSTEM VALUE VALUES
 (1, 'АСТ',        'Россия'),
 (2, 'Эксмо',      'Россия'),
 (3, 'Азбуковник', 'Россия'),
 (4, 'Интрада',    'Россия');

-- Жанры
INSERT INTO genres (id, name) OVERRIDING SYSTEM VALUE VALUES
 (1, 'классика'),
 (2, 'художественная проза'),
 (3, 'приключения'),
 (4, 'поэзия');

-- Книги
INSERT INTO books (id, title, author, publisher_id, publish_year, pages, price) OVERRIDING SYSTEM VALUE VALUES
 (1,  'Мастер и Маргарита',     'М. А. Булгаков',   1, 1967,  480,  550.00),
 (2,  'Идиот',                  'Ф. М. Достоевский',1, 1869,  672,  620.00),
 (3,  'Преступление и наказание','Ф. М. Достоевский',1, 1866,  672,  590.00),
 (4,  'Война и мир',            'Л. Н. Толстой',    2, 1869, 1280, 1450.00),
 (5,  'Евгений Онегин',         'А. С. Пушкин',     2, 1833,  256,  320.00),
 (6,  'Герой нашего времени',   'М. Ю. Лермонтов',  2, 1840,  288,  380.00),
 (7,  'Три мушкетёра',          'А. Дюма',          3, 1844,  512,  470.00),
 (8,  'Граф Монте-Кристо',      'А. Дюма',          3, 1844,  704,  560.00),
 (9,  'Отверженные',            'В. Гюго',          4, 1862, 1408, 1250.00),
 (10, 'Собор Парижской Богоматери','В. Гюго',       4, 1831,  576,  690.00);

-- Книги × жанры
INSERT INTO book_genres (book_id, genre_id) VALUES
 (1,1),(1,2),
 (2,1),
 (3,1),
 (4,1),
 (5,4),(5,1),
 (6,1),(6,2),
 (7,3),(7,2),
 (8,3),
 (9,1),(9,2),
 (10,1),(10,2);

-- Читатели
INSERT INTO readers (id, full_name, phone, registration_date) OVERRIDING SYSTEM VALUE VALUES
 (1, 'Иванов Иван Иванович',        '+79011110001', DATE '2024-02-12'),
 (2, 'Петрова Анна Николаевна',     '+79011110002', DATE '2024-05-03'),
 (3, 'Сидоров Пётр Петрович',       '+79011110003', DATE '2024-09-18'),
 (4, 'Кузнецова Мария Сергеевна',   '+79011110004', DATE '2025-01-27'),
 (5, 'Смирнов Алексей Викторович',  '+79011110005', DATE '2025-03-14'),
 (6, 'Волкова Ольга Дмитриевна',    '+79011110006', DATE '2025-06-08'),
 (7, 'Фёдоров Николай Алексеевич',  '+79011110007', DATE '2025-08-01'),
 (8, 'Морозова Екатерина Ивановна', '+79011110008', DATE '2026-07-22');

-- ============================================================================
-- Экземпляры (30 шт., по 3 на каждую книгу). Даты — относительно CURRENT_DATE.
-- ============================================================================

-- АКТИВНЫЕ ВЫДАЧИ (10): return_date IS NULL
INSERT INTO book_copies (id, book_id, reader_id, issue_date, due_date, return_date) OVERRIDING SYSTEM VALUE VALUES
 (1,  1,  1, CURRENT_DATE - 40, CURRENT_DATE - 10, NULL),  -- просрочка 10 дн
 (2,  7,  1, CURRENT_DATE -  5, CURRENT_DATE + 15, NULL),
 (3,  2,  2, CURRENT_DATE - 30, CURRENT_DATE -  5, NULL),  -- просрочка 5 дн
 (4,  4,  2, CURRENT_DATE - 10, CURRENT_DATE + 20, NULL),
 (5,  5,  2, CURRENT_DATE -  3, CURRENT_DATE + 27, NULL),
 (6,  3,  3, CURRENT_DATE - 60, CURRENT_DATE - 30, NULL),  -- просрочка 30 дн
 (7,  8,  4, CURRENT_DATE -  2, CURRENT_DATE + 28, NULL),
 (8,  9,  5, CURRENT_DATE - 20, CURRENT_DATE -  5, NULL),  -- просрочка 5 дн
 (9, 10,  5, CURRENT_DATE -  1, CURRENT_DATE + 29, NULL),
 (10, 6,  6, CURRENT_DATE - 15, CURRENT_DATE + 15, NULL);

-- ВОЗВРАЩЁННЫЕ (3): история выдачи
INSERT INTO book_copies (id, book_id, reader_id, issue_date, due_date, return_date) OVERRIDING SYSTEM VALUE VALUES
 (11, 2,  1, CURRENT_DATE - 50, CURRENT_DATE - 20, CURRENT_DATE - 25), -- в срок
 (12, 5,  3, CURRENT_DATE - 45, CURRENT_DATE - 15, CURRENT_DATE - 12),
 (13, 1,  5, CURRENT_DATE - 30, CURRENT_DATE -  1, CURRENT_DATE -  2);

-- СВОБОДНЫЕ (17): reader_id IS NULL
INSERT INTO book_copies (id, book_id, reader_id, issue_date, due_date, return_date) OVERRIDING SYSTEM VALUE VALUES
 (14,  1, NULL, NULL, NULL, NULL),
 (15,  2, NULL, NULL, NULL, NULL),
 (16,  3, NULL, NULL, NULL, NULL),
 (17,  3, NULL, NULL, NULL, NULL),
 (18,  4, NULL, NULL, NULL, NULL),
 (19,  4, NULL, NULL, NULL, NULL),
 (20,  5, NULL, NULL, NULL, NULL),
 (21,  6, NULL, NULL, NULL, NULL),
 (22,  6, NULL, NULL, NULL, NULL),
 (23,  7, NULL, NULL, NULL, NULL),
 (24,  7, NULL, NULL, NULL, NULL),
 (25,  8, NULL, NULL, NULL, NULL),
 (26,  8, NULL, NULL, NULL, NULL),
 (27,  9, NULL, NULL, NULL, NULL),
 (28,  9, NULL, NULL, NULL, NULL),
 (29, 10, NULL, NULL, NULL, NULL),
 (30, 10, NULL, NULL, NULL, NULL);

-- Секвенции (явные id выше их не сдвинули)
SELECT setval(pg_get_serial_sequence('publishers','id'),  (SELECT MAX(id) FROM publishers));
SELECT setval(pg_get_serial_sequence('genres','id'),      (SELECT MAX(id) FROM genres));
SELECT setval(pg_get_serial_sequence('books','id'),       (SELECT MAX(id) FROM books));
SELECT setval(pg_get_serial_sequence('readers','id'),     (SELECT MAX(id) FROM readers));
SELECT setval(pg_get_serial_sequence('book_copies','id'), (SELECT MAX(id) FROM book_copies));

COMMIT;
