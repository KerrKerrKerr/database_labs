# Спецификация REST API — веб-приложение «Больница» (Работа 6)

Стек: **Rust** (axum + tokio-postgres) — backend, **html/css/js** — frontend, **PostgreSQL 16** — БД `hospital` (127.0.0.1:5432).
Документ описывает договорённости, все эндпоинты, матрицу прав и детали реализации.

---

## 1. Общие соглашения

### 1.1. Базовые параметры

| Параметр | Значение |
|---|---|
| Базовый URL | `http://localhost:8080` |
| Префикс API | `/api` (frontend отдаётся как статика с корня `/`) |
| Формат данных | JSON, кодировка **UTF-8** |
| Заголовок | `Content-Type: application/json; charset=utf-8` (и в запросах, и в ответах) |
| CORS | не нужен — API и статика на одном происхождении |

### 1.2. Формат JSON

- Имена полей — **snake_case**, как в БД (`first_name`, `birth_date`, ...).
- Даты (столбцы `DATE`) — строки **ISO-8601**: `yyyy-mm-dd` (например, `"2024-01-15"`).
- `active` (SMALLINT 1/0 в БД) — в JSON **булево**: `true` / `false`.
- `salary` (NUMERIC(10,2)) — в JSON **число** (например, `85000.50`).
- `NULL` в БД — `null` в JSON.
- Список сущностей — JSON-массив объектов (не «обёртка» с полем `items`).
- Числа в пути (`{id}`) — целые; не-число в пути → `400`.

### 1.3. Формат ошибок

Всегда:

```json
{ "error": "человеческое сообщение на русском" }
```

Примеры: `{"error": "Неверный логин или пароль"}`, `{"error": "Пациент с id=99 не найден"}`.

### 1.4. Коды статусов

| Код | Когда |
|---|---|
| `200` | успех: GET, PUT, DELETE, restore, passport, login, logout, me |
| `201` | запись создана (POST) — в теле объект созданной записи |
| `400` | ошибка валидации: пустое имя, кривая дата, паспорт не 10 цифр, не найденный FK-объект |
| `401` | не авторизован: нет cookie `bd_session`, невалидный токен, неверный логин/пароль |
| `403` | авторизован, но роль не даёт права на операцию |
| `404` | запись не найдена **или не видна текущему пользователю** из-за RLS |
| `500` | ошибка PostgreSQL (иные коды), ошибка сети, внутренняя ошибка |

### 1.5. Сессия и cookie

- Сессия хранится **в памяти backend** (`HashMap`-подобная структура): токен → `{username, role, password}`.
  Перезапуск backend → все пользователи заходят заново (для учебной работы допустимо).
- Токен — случайные 32 байта в hex (или UUIDv4).
- Cookie устанавливается ответом `POST /api/login`:

  ```
  Set-Cookie: bd_session=<token>; Path=/; HttpOnly; SameSite=Lax; Max-Age=28800
  ```

  - `HttpOnly` — JS не читает токен.
  - `SameSite=Lax` — защита от CSRF при переходах.
  - `Max-Age=28800` — 8 часов.
- Сброс cookie при `POST /api/logout`:

  ```
  Set-Cookie: bd_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0
  ```

### 1.6. Двухуровневая авторизация

1. **Backend (роль)** — каждый эндпоинт проверяет роль сессии; нет права → `403`.
2. **PostgreSQL RLS** — после веб-логина backend подключается к БД **от имени залогиненного
   пользователя** (PG-роль = username). Запросы пишутся без дополнительных `WHERE`:
   - `admin` — BYPASSRLS, видит всех;
   - `doctor` — в `patients` только своих (`doctor_id = его id`);
   - `patient` — в `patients` только себя;
   - `guest` — в `patients` не видит никого (пустой список);
   - `doctors`, `departments` — видны всем ролям.

   Строка, невидимая пользователю по RLS → ответ `404` (чтобы не «светить» существование записи).

### 1.7. Модель JSON объектов

**department**

```json
{ "id": 1, "name": "Терапия", "active": true }
```

**doctor**

```json
{
  "id": 1,
  "first_name": "Анна",
  "last_name": "Смирнова",
  "middle_name": "Петровна",
  "spec_id": 1,
  "department_id": 2,
  "phone": "+79161112233",
  "email": "a.smirnova@hospital.ru",
  "hire_date": "2019-02-01",
  "salary": 95000.50,
  "active": true
}
```

**patient**

```json
{
  "id": 1,
  "first_name": "Пётр",
  "last_name": "Иванов",
  "middle_name": "Сергеевич",
  "birth_date": "1985-06-15",
  "phone": "+79162223344",
  "email": "p.ivanov@mail.ru",
  "insurance": "OMS-001234",
  "doctor_id": 1,
  "active": true,
  "passport_plain": "420407123456"
}
```

Правила полей:

| Поле | Тип | Обязательное в POST/PUT | Примечание |
|---|---|---|---|
| `id` | int | — | генерируется БД (IDENTITY) |
| `name` (departments) | string | да | не пусто |
| `first_name`, `last_name` | string | да | не пусто |
| `middle_name` | string\|null | нет | |
| `spec_id` | int\|null | нет | FK → specializations |
| `department_id` | int\|null | нет | FK → departments |
| `doctor_id` | int\|null | нет | FK → doctors (лечащий врач) |
| `phone` | string\|null | нет | ≤ 20 символов |
| `email` | string\|null | нет | ≤ 100 символов |
| `hire_date` | string\|null | нет | `yyyy-mm-dd`; `null` → `CURRENT_DATE` |
| `birth_date` | string | да | `yyyy-mm-dd` |
| `salary` | number\|null | нет | NUMERIC(10,2) |
| `insurance` | string\|null | нет | полис ОМС/ДМС |
| `active` | boolean | — | **не передаётся** в теле POST/PUT; управляется через DELETE/restore (по умолчанию `true`) |
| `passport_plain` | string\|null | — | только в **ответах**; ≠ null только у `admin` и только если паспорт установлен |

Семантика **PUT** — «полное обновление полей формы»: тело содержит все поля формы;
поле, отсутствующее в теле или равное `null`, устанавливается в `NULL`
(кроме `hire_date`: `null` → `CURRENT_DATE`).

Валидация на backend (→ `400`): непустые `name`/`first_name`/`last_name`; даты в формате
`yyyy-mm-dd` (парсятся как даты); `passport` — ровно 10 цифр; FK-ссылки на существующие записи
(иначе ошибка БД 23503 → `400` «не найденный врач/отделение/специальность»).

---

## 2. Авторизация

### 2.1. `POST /api/login` — вход в систему

**Кто:** неавторизованный.

**Запрос:**

```json
{ "username": "dr_smirnov", "password": "DrSmirnov2026!" }
```

**Ответ `200`** (+ заголовок `Set-Cookie: bd_session=...`):

```json
{ "username": "dr_smirnov", "role": "doctor" }
```

**Коды:** `200` — успех; `401` — «Неверный логин или пароль» (пользователь не существует,
неактивен (`active = 0`) или пароль не подходит — сообщения не различаются).

### 2.2. `POST /api/logout` — выход

**Кто:** любой (идемпотентно — можно вызывать и без активной сессии).

**Запрос:** пустое тело.

**Ответ `200`** (+ `Set-Cookie` на сброс `bd_session`):

```json
{ "ok": true }
```

### 2.3. `GET /api/me` — текущий пользователь

**Кто:** любой авторизованный.

**Ответ `200`:**

```json
{ "username": "admin", "role": "admin" }
```

**Коды:** `200`; `401` — нет сессии (frontend при `401` редиректит на `login.html`).

---

## 3. Отделения (departments)

Чтение — все роли; запись — только `admin`.

### 3.1. `GET /api/departments` — список

**Кто:** все авторизованные (admin, doctor, patient, guest).

**Query-параметры:** `?include_inactive=true` — включить «удалённые» (`active = false`);
по умолчанию возвращаются только активные.

**Ответ `200`:**

```json
[
  { "id": 1, "name": "Терапия", "active": true },
  { "id": 2, "name": "Хирургия", "active": true }
]
```

**Коды:** `200`; `401`.

### 3.2. `GET /api/departments/{id}` — по id

**Кто:** все авторизованные. Возвращает запись независимо от `active`
(чтобы страница удаления/восстановления могла показать «удалённую»).

**Ответ `200`:** объект department (см. 1.7).

**Коды:** `200`; `401`; `404`.

### 3.3. `POST /api/departments` — создать

**Кто:** `admin`.

**Запрос:**

```json
{ "name": "Кардиология" }
```

**Ответ `201`:** созданный объект (`id` присвоен, `active: true`).

**Коды:** `201`; `400` — пустое имя; `401`; `403`.

### 3.4. `PUT /api/departments/{id}` — обновить

**Кто:** `admin`.

**Запрос:**

```json
{ "name": "Кардиология (стационар)" }
```

**Ответ `200`:** обновлённый объект.

**Коды:** `200`; `400`; `401`; `403`; `404`.

### 3.5. `DELETE /api/departments/{id}` — удалить (soft delete)

**Кто:** `admin`. Вызывает `pr_soft_delete('departments', id)` (в БД `active = 0`).

**Запрос:** без тела.

**Ответ `200`:**

```json
{ "ok": true }
```

**Коды:** `200`; `401`; `403`; `404` — нет записи, уже удалена или не видна (RLS).

### 3.6. `POST /api/departments/{id}/restore` — восстановить

**Кто:** `admin`. Вызывает `pr_restore('departments', id)`.

**Запрос:** без тела.

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `401`; `403`; `404` — нет записи или уже активна.

---

## 4. Врачи (doctors)

Чтение — все роли; запись — только `admin`.

### 4.1. `GET /api/doctors` — список

**Кто:** все авторизованные.

**Query-параметры:** `?include_inactive=true` — включить «удалённые»; по умолчанию только активные.

**Ответ `200`:**

```json
[
  {
    "id": 1,
    "first_name": "Анна",
    "last_name": "Смирнова",
    "middle_name": "Петровна",
    "spec_id": 1,
    "department_id": 2,
    "phone": "+79161112233",
    "email": "a.smirnova@hospital.ru",
    "hire_date": "2019-02-01",
    "salary": 95000.50,
    "active": true
  }
]
```

**Коды:** `200`; `401`.

### 4.2. `GET /api/doctors/{id}` — по id

**Кто:** все авторизованные. Без фильтра по `active`.

**Ответ `200`:** объект doctor.

**Коды:** `200`; `401`; `404`.

### 4.3. `POST /api/doctors` — создать

**Кто:** `admin`.

**Запрос:**

```json
{
  "first_name": "Иван",
  "last_name": "Петров",
  "middle_name": "Иванович",
  "spec_id": 3,
  "department_id": 1,
  "phone": "+79163334455",
  "email": "i.petrov@hospital.ru",
  "hire_date": "2024-01-15",
  "salary": 85000.00
}
```

Обязательны `first_name`, `last_name`; остальное — опционально (`null` → `NULL`;
`hire_date: null` → сегодня).

**Ответ `201`:** созданный объект.

**Коды:** `201`; `400` — пустое имя, кривая дата, несуществующий `spec_id`/`department_id`; `401`; `403`.

### 4.4. `PUT /api/doctors/{id}` — обновить (все поля формы)

**Кто:** `admin`.

**Запрос:** те же поля, что в POST (полное обновление; отсутствующее поле → `NULL`).

**Ответ `200`:** обновлённый объект.

**Коды:** `200`; `400`; `401`; `403`; `404`.

### 4.5. `DELETE /api/doctors/{id}` — удалить (soft delete)

**Кто:** `admin`. → `pr_soft_delete('doctors', id)`.

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `401`; `403`; `404`.

### 4.6. `POST /api/doctors/{id}/restore` — восстановить

**Кто:** `admin`. → `pr_restore('doctors', id)`.

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `401`; `403`; `404`.

---

## 5. Пациенты (patients)

Чтение — все роли (RLS сам фильтрует, см. 1.6);
создание/обновление/восстановление — `admin`; удаление и паспорт — `admin` и `doctor`
(врач — только своих пациентов, это обеспечивает RLS).

### 5.1. `GET /api/patients` — список

**Кто:** все авторизованные. Что вернётся — решает RLS:
`admin` — все, `doctor` — свои, `patient` — себя, `guest` — пустой массив.

**Query-параметры:** `?include_inactive=true` — включить «удалённые».

**Ответ `200`:**

```json
[
  {
    "id": 1,
    "first_name": "Пётр",
    "last_name": "Иванов",
    "middle_name": "Сергеевич",
    "birth_date": "1985-06-15",
    "phone": "+79162223344",
    "email": "p.ivanov@mail.ru",
    "insurance": "OMS-001234",
    "doctor_id": 1,
    "active": true,
    "passport_plain": "420407123456"
  }
]
```

`passport_plain` заполнен **только для `admin`** и только если паспорт установлен;
для остальных ролей (или если паспорта нет) — `null`.

**Коды:** `200`; `401`.

### 5.2. `GET /api/patients/{id}` — по id

**Кто:** все авторизованные. Без фильтра по `active`.
Если пациент не принадлежит текущему врачу / не является самим пациентом — `404` (RLS).

**Ответ `200`:** объект patient (с `passport_plain` по тому же правилу).

**Коды:** `200`; `401`; `404`.

### 5.3. `POST /api/patients` — создать

**Кто:** `admin`.

**Запрос:**

```json
{
  "first_name": "Мария",
  "last_name": "Сидорова",
  "middle_name": "Алексеевна",
  "birth_date": "1990-11-30",
  "phone": "+79164445566",
  "email": "m.sidorova@mail.ru",
  "insurance": "OMS-009876",
  "doctor_id": 2
}
```

Обязательны `first_name`, `last_name`, `birth_date`.

**Ответ `201`:** созданный объект (`passport_plain: null`).

**Коды:** `201`; `400`; `401`; `403`.

### 5.4. `PUT /api/patients/{id}` — обновить (все поля формы)

**Кто:** `admin`.

**Запрос:** те же поля, что в POST (полное обновление).

**Ответ `200`:** обновлённый объект.

**Коды:** `200`; `400`; `401`; `403`; `404`.

### 5.5. `DELETE /api/patients/{id}` — удалить (soft delete)

**Кто:** `admin` и `doctor` (врач — только своих, иначе `404` из-за RLS).
→ `pr_soft_delete('patients', id)`.

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `401`; `403` (patient/guest); `404`.

### 5.6. `POST /api/patients/{id}/restore` — восстановить

**Кто:** `admin`. → `pr_restore('patients', id)`.

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `401`; `403`; `404`.

### 5.7. `POST /api/patients/{id}/passport` — установить паспорт

**Кто:** `admin` и `doctor` (врач — только своих, иначе `404` из-за RLS).
→ `pr_set_passport(id, passport)` (шифрование в БД).

**Запрос:**

```json
{ "passport": "421007123456" }
```

`passport` — ровно **10 цифр**, иначе `400` («Номер паспорта должен состоять из 10 цифр»).

**Ответ `200`:** `{ "ok": true }`.

**Коды:** `200`; `400`; `401`; `403` (patient/guest); `404`.

---

## 6. Вспомогательный эндпоинт (справочник для выпадающих списков)

### 6.1. `GET /api/specializations` — список специальностей

**Кто:** все авторизованные. Используется frontend для `<select>` на форме врача.

**Ответ `200`:**

```json
[ { "id": 1, "name": "Терапевт" }, { "id": 2, "name": "Хирург" } ]
```

**Коды:** `200`; `401`. (Возвращает только активные.)

---

### 6.2 Диагнозы пациентов (`patient_diagnoses`)

Таблица `patient_diagnoses(id, patient_id, disease_id, doctor_id, diagnosis_date, notes, active)`.
Врач **читает и правит** диагнозы **своих** пациентов; пациент видит только свои;
гость — нет доступа (нет GRANT SELECT). Разграничение — RLS-политики БД
(`diag_doctor`, `diag_doctor_ins`, `diag_doctor_upd`, `diag_own`), поэтому в SQL
нет дополнительных `WHERE` по врачу.

#### 6.2.1 `GET /api/diagnoses` — список

Query: `patient_id=<n>` (необязательно — фильтр по пациенту),
`include_inactive=true` (необязательно — показывать soft-удалённые).

**Ответ `200`:**

```json
[
  {
    "id": 18,
    "patient_id": 3,
    "disease_id": 2,
    "doctor_id": 1,
    "diagnosis_date": "2025-08-15",
    "notes": "Сахарный диабет 2 типа, выявлен",
    "active": true,
    "patient_name": "Васильев Пётр Константинович",
    "doctor_name": "Смирнов Алексей Иванович",
    "disease_name": "Сахарный диабет 2-го типа",
    "icd_code": "E11.9"
  }
]
```

`patient_name`, `doctor_name`, `disease_name`, `icd_code` — производные поля
(JOIN'ы), в таблице БД не хранятся. Порядок — по дате (свежие сверху).

**Коды:** `200`; `401`; `403` (guest — нет GRANT SELECT на таблицу).

#### 6.2.2 `GET /api/diagnoses/{id}` — по id

`200` объект (как выше); `404` — нет записи **или не видна по RLS**.

#### 6.2.3 `POST /api/diagnoses` — создать

```json
{ "patient_id": 3, "disease_id": 5, "diagnosis_date": "2025-09-01", "notes": "обострение" }
```

- `patient_id`, `disease_id` — обязательны; `diagnosis_date` — `null`/нет → `CURRENT_DATE`;
  `notes` — необязательно.
- `doctor_id` не передаётся: берётся из `get_my_doctor_id()` (для врача), для admin — `null`
  (или явное значение в запросе).
- Валидация: пациент и заболевание должны существовать и быть видимы вызывающему
  (для врача — «свой» пациент), иначе `404`.

**Коды:** `201` + объект; `400` (не указан пациент/болезнь); `403`; `404`.

#### 6.2.4 `PUT /api/diagnoses/{id}` — обновить

```json
{ "disease_id": 5, "diagnosis_date": "2025-09-01", "notes": "изменено" }
```

`patient_id` **не меняется** (диагноз принадлежит пациенту). `200` + объект;
`404` — нет записи / не видна по RLS.

#### 6.2.5 `DELETE /api/diagnoses/{id}` — удалить (soft)

`CALL pr_soft_delete('patient_diagnoses', id)` → `active = 0`. `200 {"ok": true}`.
Жёсткий `DELETE` в БД запрещён триггером `trg_no_hard_delete`.

#### 6.2.6 `POST /api/diagnoses/{id}/restore` — восстановить

`CALL pr_restore('patient_diagnoses', id)` → `active = 1` (только admin).

### 6.3 Справочник заболеваний

`GET /api/diseases` → `[ { "id": 1, "icd_code": "I10", "name": "Гипертоническая болезнь" } ]`
(активные, по алфавиту). Используется для `<select>` на форме диагноза.

---

## 7. Матрица прав по ролям

| Операция | admin | doctor | patient | guest |
|---|:---:|:---:|:---:|:---:|
| `GET /api/departments[/{id}]` | ✓ | ✓ | ✓ | ✓ |
| `POST/PUT/DELETE/restore` departments | ✓ | – | – | – |
| `GET /api/doctors[/{id}]` | ✓ | ✓ | ✓ | ✓ |
| `POST/PUT/DELETE/restore` doctors | ✓ | – | – | – |
| `GET /api/patients[/{id}]` | ✓ (все) | ✓ (свои) | ✓ (себя) | ✓ (пусто) |
| `POST/PUT/restore` patients | ✓ | – | – | – |
| `DELETE /api/patients/{id}` | ✓ | ✓ (свои) | – | – |
| `POST /api/patients/{id}/passport` | ✓ | ✓ (свои) | – | – |
| `GET /api/specializations` | ✓ | ✓ | ✓ | ✓ |
| `GET /api/diagnoses[/{id}]` | ✓ (все) | ✓ (свои пациенты) | ✓ (свои) | 403 |
| `POST /api/diagnoses` | ✓ | ✓ (свои пациенты) | – | – |
| `PUT /api/diagnoses/{id}` | ✓ | ✓ (свои пациенты) | – | – |
| `DELETE /api/diagnoses/{id}` | ✓ | ✓ (свои пациенты) | – | – |
| `POST /api/diagnoses/{id}/restore` | ✓ | – | – | – |
| `GET /api/diseases` | ✓ | ✓ | ✓ | ✓ |
| login/logout/me | ✓ | ✓ | ✓ | ✓ |

Легенда: «✓ (свои)» — RLS ограничивает выборку своими записями; «–» — `403`
(для GET-операций `guest`/`patient` в patients — `200` с пустым/ограниченным списком).

---

## 8. Подготовка БД (одноразовый SQL)

В текущей БД (Работы 1–3) есть три шероховатости для веб-приложения. Выполнить один раз
(от `postgres`) перед запуском backend:

```sql
-- 1. Роль patient не имеет SELECT на departments, а по ТЗ «departments видят все роли».
GRANT SELECT ON departments TO patient_role;

-- 2. У guest нет даже SELECT на patients: без GRANT запрос упёрся бы в
--    «permission denied» (500), а нужно — пустой список.
--    RLS-политики для guest_role нет, поэтому после GRANT он увидит 0 строк.
GRANT SELECT ON patients TO guest_role;

-- 3. pr_soft_delete — SECURITY INVOKER: внутри выполняется
--    «UPDATE patients SET active = 0 ...» от имени вызвавшего.
--    У doctor_role на patients есть только SELECT-политика RLS, поэтому
--    врачу UPDATE не «видит» даже своих пациентов. Добавляем UPDATE-политику.
CREATE POLICY patients_doctor_upd ON patients FOR UPDATE TO doctor_role
    USING (doctor_id = get_my_doctor_id());

-- 4. EXECUTE на процедурах — всем ролям (по условию работы).
GRANT EXECUTE ON PROCEDURE pr_soft_delete(TEXT, INT) TO doctor_role, patient_role, guest_role;
GRANT EXECUTE ON PROCEDURE pr_restore(TEXT, INT)     TO doctor_role, patient_role, guest_role;
```

Примечания:

- `pr_set_passport` — SECURITY DEFINER (владелец `postgres`), поэтому врачу RLS внутри
  процедуры не мешает; отдельная политика не нужна.
- `fn_get_passport` имеет `EXECUTE` только у `admin` — в SQL мы вызываем её через
  `CASE WHEN current_user = 'admin' ... END`, поэтому другие роли её «не трогают».
- На стенде `pg_hba.conf`: localhost (127.0.0.1/::1) — `trust`, поэтому TCP-подключение
  с паролем работает; пароль передаём «настоящий» (PG-пароль = пароль веб-лога).

---

## 9. Детали для backend (Rust, axum + tokio-postgres)

### 9.1. Crate'ы

| Crate | Назначение |
|---|---|
| `axum` (0.7+) | HTTP-фреймворк, роутинг, extractors |
| `tokio` (full) | асинхронный runtime |
| `tokio-postgres` (0.7+, feature `chrono`) | пул подключений к PG |
| `serde`, `serde_json` | JSON |
| `chrono` | даты `NaiveDate` (декодирование DATE, сериализация `yyyy-mm-dd`) |
| `bcrypt` (0.15) | проверка `password_hash` при логине |
| `dashmap` | thread-safe in-memory сессии и кэш пулов |
| `uuid` (v4) | токены сессий |
| `tower-http` (feature `fs`) | отдача статики (`ServeDir`) |
| `tracing` / `tracing-subscriber` (опц.) | логи |

### 9.2. Состояние приложения

```rust
use std::sync::Arc;
use dashmap::DashMap;
use tokio_postgres::Pool;

#[derive(Clone)]
struct AppState {
    service:  Pool,                          // постоянное подключение ОТ ИМЕНИ admin (для /api/login)
    sessions: Arc<DashMap<String, Session>>, // token -> сессия (в памяти)
    pools:    Arc<DashMap<String, Pool>>,    // username -> пул «от имени пользователя»
}

#[derive(Clone)]
struct Session {
    username: String,   // = PG-роль
    role:       String, // admin | doctor | patient | guest
    password:   String, // пароль логина = пароль PG; нужен для открытия пула
}
```

Инициализация `service` (от `admin`, для проверки логина — у админа есть SELECT на `users`):

```rust
let cfg = tokio_postgres::Config::new()
    .host("127.0.0.1").port(5432).dbname("hospital")
    .user("admin").password(std::env::var("PG_ADMIN_PASSWORD").unwrap_or("Admin2026!".into()));
let service = Pool::connect(cfg.make_conn_conf(), tokio_postgres::NoTls)?;
```

> TLS не нужен: localhost. Параметры (хост/порт/БД/админ-логин) лучше вынести в env.

### 9.3. Чтение cookie и сессии

Cookie берём из заголовка `Cookie` вручную (без сторонних crate'ов):

```rust
fn session_from_headers(state: &AppState, headers: &axum::http::HeaderMap) -> Result<Session, ApiError> {
    let token = headers
        .get(axum::http::header::COOKIE)
        .and_then(|v| v.to_str().ok())
        .and_then(|line| line.split(';')
            .map(str::trim)
            .find_map(|kv| kv.strip_prefix("bd_session=")))
        .map(str::to_string)
        .ok_or(ApiError::Unauthorized)?;
    state.sessions.get(&token).map(|s| s.value().clone()).ok_or(ApiError::Unauthorized)
}
```

Гард по роли (вызывается в каждом обработчике после получения сессии):

```rust
fn require_role(s: &Session, allowed: &[&str]) -> Result<(), ApiError> {
    if allowed.iter().any(|r| *r == s.role) { Ok(()) } else { Err(ApiError::Forbidden) }
}
```

### 9.4. Пулы подключений «per username»

Ключевой момент: **запрос выполняется от имени залогиненного PG-пользователя**, поэтому RLS
работает «из коробки». Пул создаём лениво и кэшируем по username:

```rust
async fn user_pool(state: &AppState, s: &Session) -> Result<Pool, ApiError> {
    if let Some(p) = state.pools.get(&s.username) {
        return Ok(p.value().clone());
    }
    let cfg = tokio_postgres::Config::new()
        .host("127.0.0.1").port(5432).dbname("hospital")
        .user(&s.username).password(&s.password);
    let pool = Pool::connect(cfg.make_conn_conf(), tokio_postgres::NoTls)
        .await.map_err(|e| ApiError::Db(e.to_string()))?;
    Ok(state.pools.entry(s.username.clone()).or_insert(pool).clone())
}
```

### 9.5. Логин

```rust
async fn login(State(state): State<AppState>, Json(body): Json<LoginBody>) -> Result<impl IntoResponse, ApiError> {
    let client = state.service.acquire().await?;
    let row = client.query_one(
        "SELECT username, password_hash, role, active FROM users WHERE username = $1",
        &[&body.username]).await?;
    let hash: String  = row.get(1);
    let role:   String = row.get(2);
    let active: i32   = row.get(3);

    if active != 1 || !bcrypt::verify(&body.password, &hash).map_err(|_| ApiError::BadRequest("Пользователь не найден или неактивен".into()))? {
        return Err(ApiError::BadRequest("Неверный логин или пароль".into())); // -> 401
    }
    let token = uuid::Uuid::new_v4().simple().to_string(); // 32 байта hex
    state.sessions.insert(token.clone(), Session {
        username: body.username.clone(), role, password: body.password,
    });
    // 200 + Set-Cookie: bd_session=<token>; Path=/; HttpOnly; SameSite=Lax; Max-Age=28800
    Ok(([(axum::http::header::SET_COOKIE,
          format!("bd_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=28800"))],
        Json(serde_json::json!({ "username": body.username, "role": role }))))
}
```

`logout` — `sessions.remove(token)` + `Set-Cookie` с `Max-Age=0`, ответ `{"ok": true}`.
`me` — `session_from_headers(...)` → `{"username": ..., "role": ...}`, иначе 401.

### 9.6. Ошибки и маппинг PgError

```rust
enum ApiError {
    BadRequest(String),  // 400
    Unauthorized,        // 401
    Forbidden,           // 403
    NotFound,            // 404
    Db(String),          // 500
}
```

Маппинг ошибок PostgreSQL:

| Код `PgError` | Ситуация | HTTP |
|---|---|---|
| `23503` (FK violation) | `doctor_id`/`department_id`/`spec_id` на несуществующую запись | 400 «Не найденный врач/отделение/специальность» |
| `P0001` (RAISE EXCEPTION) | `pr_soft_delete`/`pr_restore`: «не найдена или уже удалена/активна» | 404 |
| `42501` (permission denied) | не должно случаться после GRANT'ов из раздела 8 | 500 |
| прочие | | 500 |

```rust
fn map_pg(e: tokio_postgres::Error) -> ApiError {
    match e.as_db_error() {
        Some(db) => match db.code().as_str() {
            "23503" => ApiError::BadRequest("Ссылается несуществующая запись (врач, отделение или специальность)".into()),
            "P0001" => ApiError::NotFound,
            _       => ApiError::Db(db.message().to_string()),
        },
        None => ApiError::Db(e.to_string()),
    }
}
```

### 9.7. Точные SQL-запросы по эндпоинтам

Общий блок выборки пациентов (используется в 5.1, 5.2 и в RETURNING 5.3/5.4) —
`passport_plain` вычисляется только для `admin`, чтобы другие роли не вызывали
`fn_get_passport` (у них на неё нет `EXECUTE`):

```sql
-- PATIENT_COLS (с passport_plain)
id, first_name, last_name, middle_name, birth_date, phone, email,
insurance, doctor_id, active,
CASE WHEN current_user = 'admin' AND passport_number IS NOT NULL
     THEN fn_get_passport(id) END AS passport_plain
```

**Авторизация**

```sql
-- POST /api/login (подключение service, от имени admin)
SELECT username, password_hash, role, active FROM users WHERE username = $1;
```

**Departments**

```sql
-- GET /api/departments
SELECT id, name, active FROM departments WHERE active = 1 ORDER BY id;
-- GET /api/departments?include_inactive=true
SELECT id, name, active FROM departments ORDER BY id;

-- GET /api/departments/{id}
SELECT id, name, active FROM departments WHERE id = $1;      -- 0 строк -> 404

-- POST /api/departments
INSERT INTO departments (name) VALUES ($1)
RETURNING id, name, active;

-- PUT /api/departments/{id}
UPDATE departments SET name = $1 WHERE id = $2
RETURNING id, name, active;                                   -- 0 строк -> 404

-- DELETE /api/departments/{id}   (2 шага)
SELECT 1 FROM departments WHERE id = $1;                      -- проверка видимости, 0 -> 404
CALL pr_soft_delete('departments', $1);

-- POST /api/departments/{id}/restore
SELECT 1 FROM departments WHERE id = $1;
CALL pr_restore('departments', $1);
```

**Doctors**

```sql
-- GET /api/doctors
SELECT id, first_name, last_name, middle_name, spec_id, department_id,
       phone, email, hire_date, salary, active
FROM doctors WHERE active = 1 ORDER BY last_name, first_name;
-- GET /api/doctors?include_inactive=true — без «WHERE active = 1»

-- GET /api/doctors/{id}
SELECT id, first_name, last_name, middle_name, spec_id, department_id,
       phone, email, hire_date, salary, active
FROM doctors WHERE id = $1;

-- POST /api/doctors
INSERT INTO doctors (first_name, last_name, middle_name, spec_id, department_id,
                     phone, email, hire_date, salary)
VALUES ($1, $2, $3, $4, $5, $6, $7, COALESCE($8, CURRENT_DATE), $9)
RETURNING id, first_name, last_name, middle_name, spec_id, department_id,
          phone, email, hire_date, salary, active;

-- PUT /api/doctors/{id}
UPDATE doctors SET
    first_name    = $1,
    last_name     = $2,
    middle_name   = $3,
    spec_id       = $4,
    department_id = $5,
    phone         = $6,
    email         = $7,
    hire_date     = COALESCE($8, CURRENT_DATE),
    salary        = $9
WHERE id = $10
RETURNING id, first_name, last_name, middle_name, spec_id, department_id,
          phone, email, hire_date, salary, active;

-- DELETE /api/doctors/{id}
SELECT 1 FROM doctors WHERE id = $1;
CALL pr_soft_delete('doctors', $1);

-- POST /api/doctors/{id}/restore
SELECT 1 FROM doctors WHERE id = $1;
CALL pr_restore('doctors', $1);
```

**Patients**

```sql
-- GET /api/patients
SELECT PATIENT_COLS
FROM patients
WHERE active = 1
ORDER BY last_name, first_name;
-- GET /api/patients?include_inactive=true — без «WHERE active = 1»
-- (RLS фильтрует «своих» автоматически — WHERE по роли не нужен!)

-- GET /api/patients/{id}
SELECT PATIENT_COLS FROM patients WHERE id = $1;              -- 0 строк -> 404

-- POST /api/patients
INSERT INTO patients (first_name, last_name, middle_name, birth_date,
                      phone, email, insurance, doctor_id)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
RETURNING PATIENT_COLS;

-- PUT /api/patients/{id}
UPDATE patients SET
    first_name  = $1,
    last_name   = $2,
    middle_name = $3,
    birth_date  = $4,
    phone       = $5,
    email       = $6,
    insurance   = $7,
    doctor_id   = $8
WHERE id = $9
RETURNING PATIENT_COLS;

-- DELETE /api/patients/{id}   (admin и doctor; RLS видит «своих»)
SELECT 1 FROM patients WHERE id = $1;                         -- 0 -> 404 (нет или не свой)
CALL pr_soft_delete('patients', $1);

-- POST /api/patients/{id}/restore   (admin)
SELECT 1 FROM patients WHERE id = $1;
CALL pr_restore('patients', $1);

-- POST /api/patients/{id}/passport  (admin и doctor)
SELECT 1 FROM patients WHERE id = $1;                         -- 0 -> 404
CALL pr_set_passport($1, $2);
```

**Specializations**

```sql
-- GET /api/specializations
SELECT id, name FROM specializations WHERE active = 1 ORDER BY id;
```

Пояснения:

- `SELECT 1 ...` перед `CALL` — «пре-чек»: даёт корректный 404 и учитывает RLS
  (врач, удаляющий чужого пациента, не дойдёт до `CALL`).
- Типы параметров: `id` — `i32`, даты — `chrono::NaiveDate`, `salary` — `f64`
  (NUMERIC декодируется в `f64`), `middle_name`/`phone`/... — `Option<String>`,
  `active` декодируется из `i16` и маппится в `bool`.
- В `PUT` поле `active` **не обновляется** (управляется DELETE/restore).
- `passport_number` (шифр) наружу не отдаём — только `passport_plain`.

### 9.8. Роутер

```rust
axum::Router::new()
    .route("/api/login",            post(login))
    .route("/api/logout",           post(logout))
    .route("/api/me",               get(me))
    .route("/api/departments",      get(departments_list).post(department_create))
    .route("/api/departments/{id}", get(department_get).put(department_update).delete(department_delete))
    .route("/api/departments/{id}/restore", post(department_restore))
    .route("/api/doctors",          get(doctors_list).post(doctor_create))
    .route("/api/doctors/{id}",     get(doctor_get).put(doctor_update).delete(doctor_delete))
    .route("/api/doctors/{id}/restore", post(doctor_restore))
    .route("/api/patients",         get(patients_list).post(patient_create))
    .route("/api/patients/{id}",    get(patient_get).put(patient_update).delete(patient_delete))
    .route("/api/patients/{id}/restore", post(patient_restore))
    .route("/api/patients/{id}/passport", post(patient_set_passport))
    .route("/api/specializations",  get(specializations_list))
    .fallback_service(tower_http::services::ServeDir::new("static"))
    .with_state(state)
```

Каждый обработчик (кроме login) начинается с:
`let s = session_from_headers(&state, &headers)?;  // 401` → `let pool = user_pool(&state, &s).await?;`
→ `require_role(&s, &[...])?;  // 403` → SQL из раздела 9.7.

---

## 10. Детали для frontend (html/css/js)

### 10.1. Страницы и данные

| Файл | Назначение | Эндпоинты |
|---|---|---|
| `login.html` | Вход: поля «Логин», «Пароль» | `POST /api/login` |
| `index.html` | Три списка: «Отделения», «Врачи», «Пациенты» (таблицы) | `GET /api/me`, `GET /api/departments`, `GET /api/doctors`, `GET /api/patients` |
| `edit.html?entity=<ent>&id=<n>` | Форма создания (без `id`) / редактирования; `entity` ∈ {departments, doctors, patients} | `GET /api/{entity}/{id}` (при редактировании), `POST /api/{entity}` (создание), `PUT /api/{entity}/{id}` (сохранение), `GET /api/departments` (справочник «Отделение»), `GET /api/doctors` (справочник «Лечащий врач»), `GET /api/specializations` (справочник «Специальность»), `POST /api/patients/{id}/passport` (кнопка «Паспорт») |
| `delete.html?entity=<ent>&id=<n>` | Карточка записи + «Подтвердить удаление» / «Восстановить» | `GET /api/{entity}/{id}`, `DELETE /api/{entity}/{id}`, `POST /api/{entity}/{id}/restore` |

Общая обёртка для fetch (cookie отправляется автоматически — same origin;
явно указываем `credentials: 'same-origin'`):

```js
async function api(path, opts = {}) {
  const res = await fetch(path, {
    credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json' },
    ...opts,
  });
  if (res.status === 401) { location.href = 'login.html'; throw new Error('не авторизован'); }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || ('HTTP ' + res.status));
  return data;
}
```

Поведение страниц:

- **login.html** — `POST /api/login {username, password}`; `200` → `location.href = 'index.html'`;
  `401` → показать «Неверный логин или пароль».
- **index.html** — при загрузке: `me = await api('/api/me')` (роль), затем три GET-списка и
  отрисовка таблиц. Для `admin` — дополнительная кнопка «Показать удалённые»,
  перезапрашивающая списки с `?include_inactive=true` (столбец «Активен» показывает true/false).
- **edit.html** — при наличии `id`: `GET /api/{entity}/{id}` → заполнить форму;
  иначе пустая форма. Справочные `<select>` (`department_id`, `doctor_id`, `spec_id`)
  заполняются отдельными GET-запросами; первый вариант — «— не выбран —» (`null`).
  Кнопка «Паспорт» (только patients, существующая запись, роли admin/doctor):
  `const p = prompt('Номер паспорта (10 цифр)')` → `POST /api/patients/{id}/passport`.
- **delete.html** — `GET /api/{entity}/{id}` → показать поля; кнопка «Подтвердить удаление»
  → `DELETE` → назад в `index.html`; если запись уже `active: false` — показывать
  «Восстановить» → `POST .../restore`. Ошибки `403/404/500` — алерт с `data.error`.

### 10.2. Адаптация интерфейса под роль

```js
const me = await api('/api/me');           // { username, role }
const role = me.role;
const isAdmin  = role === 'admin';
const isDoctor = role === 'doctor';
```

| Элемент | admin | doctor | patient | guest |
|---|:---:|:---:|:---:|:---:|
| «Добавить» (все три списка) | ✓ | – | – | – |
| «Редактировать» (все три списка) | ✓ | – | – | – |
| «Удалить» в doctors / departments | ✓ | – | – | – |
| «Удалить» в patients | ✓ | ✓ | – | – |
| «Паспорт» в patients (установить) | ✓ | ✓ | – | – |
| Колонка «Паспорт» (значение `passport_plain`) | ✓ | – | – | – |
| «Восстановить» (delete.html) | ✓ | – | – | – |

Принцип: скрывать кнопку = `btn.style.display = 'none'`. Защита от «хитрых» всё равно
на backend (403), frontend лишь прячет лишнее. Для `patient` и `guest` таблицы
только для чтения; `guest` видит пустую таблицу «Пациенты» — это нормально (RLS).

### 10.3. Русские подписи UI (справочно)

| Поле (JSON) | Подпись в UI |
|---|---|
| `name` | Наименование |
| `first_name` / `last_name` / `middle_name` | Имя / Фамилия / Отчество |
| `spec_id` | Специальность |
| `department_id` | Отделение |
| `doctor_id` | Лечащий врач |
| `phone` | Телефон |
| `email` | Электронная почта |
| `hire_date` | Дата приёма на работу |
| `salary` | Зарплата |
| `birth_date` | Дата рождения |
| `insurance` | Полис ОМС/ДМС |
| `passport_plain` | Паспорт |
| `active` | Активен |

Кнопки: «Добавить», «Редактировать», «Удалить», «Восстановить», «Паспорт»,
«Сохранить», «Отмена», «Подтвердить удаление», «Войти», «Выйти».
Шапки таблиц: «Отделения», «Врачи», «Пациенты».

### 10.4. Стек фронтенда

- Чистый HTML/CSS/JS (без фреймворков): `static/login.html`, `static/index.html`,
  `static/edit.html`, `static/delete.html`, `static/css/style.css`, `static/js/app.js`.
- Backend отдаёт `static/` как `fallback_service` (раздел 9.8) — отдельный web-сервер не нужен.
- Все запросы — `fetch(..., { credentials: 'same-origin' })` (cookie `bd_session`
  уезжает в backend автоматически).
- При `401` с любого запроса — редирект на `login.html`.
- Выход: кнопка «Войти/Выйти» в шапке `index.html` → `POST /api/logout` → `login.html`.

---

## 11. Сводка эндпоинтов

| # | Метод | Путь | Кто |
|---|---|---|---|
| 1 | POST | `/api/login` | неавторизованный |
| 2 | POST | `/api/logout` | любой |
| 3 | GET | `/api/me` | любой |
| 4 | GET | `/api/departments` | все |
| 5 | GET | `/api/departments/{id}` | все |
| 6 | POST | `/api/departments` | admin |
| 7 | PUT | `/api/departments/{id}` | admin |
| 8 | DELETE | `/api/departments/{id}` | admin |
| 9 | POST | `/api/departments/{id}/restore` | admin |
| 10 | GET | `/api/doctors` | все |
| 11 | GET | `/api/doctors/{id}` | все |
| 12 | POST | `/api/doctors` | admin |
| 13 | PUT | `/api/doctors/{id}` | admin |
| 14 | DELETE | `/api/doctors/{id}` | admin |
| 15 | POST | `/api/doctors/{id}/restore` | admin |
| 16 | GET | `/api/patients` | все (RLS) |
| 17 | GET | `/api/patients/{id}` | все (RLS) |
| 18 | POST | `/api/patients` | admin |
| 19 | PUT | `/api/patients/{id}` | admin |
| 20 | DELETE | `/api/patients/{id}` | admin, doctor |
| 21 | POST | `/api/patients/{id}/restore` | admin |
| 22 | POST | `/api/patients/{id}/passport` | admin, doctor |
| 23 | GET | `/api/specializations` | все (справочник) |
