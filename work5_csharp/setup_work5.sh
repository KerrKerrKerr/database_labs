#!/usr/bin/env bash
# ============================================================================
# РАБОТА 5. Сетап: БД files_db (таблица files) + тестовый каталог из 12 файлов
# ============================================================================
set -eu
H=127.0.0.1
PSQL="psql -h $H -U postgres -v ON_ERROR_STOP=1 -q"
export PGPASSWORD=hospital2026

CATALOG=/home/ker/bd_project/work5_csharp/test_catalog

echo "== Пересоздаю БД files_db =="
$PSQL -d postgres -c "DROP DATABASE IF EXISTS files_db;"
$PSQL -d postgres -c "CREATE DATABASE files_db;"
$PSQL -d files_db <<'SQL'
CREATE TABLE files (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name_file   TEXT NOT NULL,
    ext_file    TEXT NOT NULL DEFAULT '',
    date_file   TIMESTAMP NOT NULL,
    UNIQUE (name_file, ext_file)
);
COMMENT ON TABLE files IS 'Файлы каталога: имя без расширения, расширение, дата изменения';
SQL
echo "   таблица files создана"

echo "== Создаю тестовый каталог ($CATALOG) =="
rm -rf "$CATALOG"
mkdir -p "$CATALOG"
add_file() { # имя  содержимое
    printf '%s\n' "$2" > "$CATALOG/$1"
}
add_file "отчёт_2025.txt"      "Годовой отчёт 2025"
add_file "отчёт_2026.txt"      "Годовой отчёт 2026"
add_file "заметки.md"          "# Заметки\n- купить молоко"
add_file "бюджет.xlsx"         "Бюджет в формате xlsx (заглушка)"
add_file "презентация.pptx"    "Презентация (заглушка)"
add_file "счёт_001.pdf"        "Счёт №001 (заглушка)"
add_file "фото_скан.jpg"       "Фото (заглушка)"
add_file "архив_резерв.zip"    "Архив (заглушка)"
add_file "экспорт_данных.csv"  "id;имя;сумма\n1;А;100\n2;Б;200"
add_file "конфиг_приложения.json" '{"debug": false, "port": 8080}'
add_file "readme.txt"          "Описание проекта"
add_file "музыка_образец.mp3"  "Аудио (заглушка)"

COUNT=$(ls -1 "$CATALOG" | wc -l)
echo "   файлов создано: $COUNT"

echo ""
echo "Готово: БД files_db (пустая таблица files) + каталог из $COUNT файлов."
