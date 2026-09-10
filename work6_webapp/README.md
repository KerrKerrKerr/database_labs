# РАБОТА 6. Web-приложение «Больница»: Rust backend + html/css/js frontend

**Задание:** web-приложение поверх БД «Больница» (Работа 1). Вместо C#/ASP.NET —
**Rust backend (axum + tokio-postgres)** + **html/css/js frontend**. Авторизация
перед входом, CRUD по БД, роли управляют видимостью, ORM-требования
(латинские snake_case имена, PK — счётчик/IDENTITY — уже выполнены в Работе 1).

**Стек:** Rust (axum 0.8 + tokio-postgres + deadpool-postgres + bcrypt + chrono),
чистый HTML/CSS/JS (без фреймворков и CDN), PostgreSQL 16 (`hospital`).

## Структура

```
work6_webapp/
├── API_SPEC.md        (спецификация REST API: 23 эндпоинта, SQL, матрица прав)
├── db_prep.sql        (подготовка БД: GRANT'ы + UPDATE-политика RLS для врача)
├── backend/           (Rust: axum + tokio-postgres)
│   ├── Cargo.toml
│   └── src/ (main.rs, state.rs, auth.rs, departments.rs, doctors.rs, patients.rs, specializations.rs, error.rs)
├── frontend/          (статика, отдаётся backend'ом)
│   ├── login.html  index.html  edit.html  delete.html
│   ├── css/style.css
│   └── js/app.js
├── demo_work6.sh      (подготовка + сборка + запуск + смоук-тест API)
└── e2e_test.js        (E2E в headless-браузере, 26 проверок)
```

## Как устроено

### Авторизация (двухуровневая)
1. **Backend (роль):** `POST /api/login {username, password}` → проверка bcrypt-хеша
   из `users` (подключение от имени `admin`) → cookie `bd_session` (HttpOnly,
   SameSite=Lax, 8 ч), сессии в памяти. Каждый эндпоинт проверяет роль сессии
   (нет права → `403`).
2. **PostgreSQL RLS:** после логина backend ходит в БД **от имени
   залогиненного PG-пользователя** (username = PG-роль, пароль = пароль логина;
   пул на пользователя, кэш). RLS сам фильтрует: admin — все, doctor — свои
   пациенты, patient — себя, guest — пусто. Строка «не видна» → `404`.

### CRUD и soft delete
Три сущности: **departments, doctors, patients** (list / get / create / update /
delete / restore). Удаление — **soft** через `pr_soft_delete(table, id)`
(`active = 1→0`), восстановление — `pr_restore`. Жёсткий `DELETE` в БД блокируется
триггером `trg_no_hard_delete` — его не трогаем. Паспорт пациента — `pr_set_passport`
(шифрование pgcrypto в БД, 10 цифр).

### Матрица прав (кратко)
| Операция | admin | doctor | patient | guest |
|---|:---:|:---:|:---:|:---:|
| читать departments/doctors | ✓ | ✓ | ✓ | ✓ |
| писать departments/doctors | ✓ | – | – | – |
| читать patients | все | свои | себя | пусто |
| создать/обновить patients | ✓ | – | – | – |
| удалить patient | ✓ | свои | – | – |
| паспорт patient | ✓ | свои | – | – |
| passport_plain в ответе | ✓ | – | – | – |

### Frontend
`login.html` (вход), `index.html` (3 таблицы + «Показать удалённые» для admin),
`edit.html?entity=&id=` (создание/редактирование, справочники-select, кнопка
«Паспорт»), `delete.html?entity=&id=` (удаление/восстановление). Кнопки скрываются
по роли (`canAdd/canEdit/canDelete/canSetPassport`); защита всё равно на backend.
Все запросы — `fetch(..., {credentials:'same-origin'})`; `401` → `login.html`.

## Подготовка БД (`db_prep.sql`, от postgres, идемпотентно)
- `GRANT SELECT ON departments TO patient_role/guest_role;` (departments видят все)
- `GRANT SELECT ON patients TO guest_role;` (иначе `permission denied` вместо пустого списка)
- `GRANT SELECT ON specializations TO patient_role;`
- `CREATE POLICY patients_doctor_upd ON patients FOR UPDATE TO doctor_role USING (doctor_id = get_my_doctor_id());`
  (иначе `pr_soft_delete`/UPDATE врача «не видят» даже своих пациентов)
- `GRANT EXECUTE ON PROCEDURE pr_soft_delete/pr_restore TO doctor_role, patient_role, guest_role;`

## Запуск

```bash
./demo_work6.sh              # подготовка БД + сборка + запуск + смоук-тест API
# вручную:
psql -h 127.0.0.1 -U postgres -d hospital -f db_prep.sql
cd backend && cargo build --release
./target/release/backend     # http://localhost:8080
```
После этого в браузере: **http://localhost:8080/login.html**
(логины: admin/Admin2026! · dr_smirnov/DrSmirnov2026! · guest/Guest2026! · ...)

## Проверено

### Смоук-тест API (demo_work6.sh)
- логин admin/doctor/guest → 200 + cookie; неверный логин / без cookie → 401; нет записи → 404
- admin: пациенты **17** (с `passport_plain`); doctor dr_smirnov: **3 своих** (RLS, без паспорта); guest: `[]` пациентов, 10 врачей
- права: `POST /api/departments` как doctor → **403**, как admin → **201**
- soft delete → `active=false` → restore → `active=true`
- паспорт: `pr_set_passport` 200 / 5 цифр → 400 «10 цифр»
- статика: `/`, `login/index/edit/delete.html`, `css`, `js` → все **200**

### E2E в headless-браузере (e2e_test.js, 26 проверок — ВСЕ OK)
- логин (верный/неверный), username в шапке
- admin: 5 отделений / 10 врачей / 17 пациентов, колонка «Паспорт», «Показать удалённые» (5→7)
- doctor: 3 пациента, без колонки «Паспорт», «Добавить» скрыт; guest: 0 пациентов / 10 врачей; patient: 1 (себя)
- CRUD через UI: создание отделения → в списке → «Удалить» (delete.html) → исчезает из активных → «Восстановить» → возвращается
- редактирование пациента: форма заполнена (first_name «Пётр»)

> E2E требует `playwright` (npm) и chromium; скрипт запускается с кэшированным
> браузером: `node e2e_test.js` (нужен запущенный backend на :8080).
