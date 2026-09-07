# РАБОТА 2. РЕПЛИКАЦИЯ ТРАНЗАКЦИЙ И СЛИЯНИЕ БД (PostgreSQL 16)

> Перенос transactional replication / merge replication из MS SQL на PostgreSQL:
> собственный «агент репликации» + журнал изменений в основной БД
> (аналог: Log Reader → distribution DB → Agent).

## Задача 1. Репликация на 2 подписчика

**Схема** (всё на одном SQL-сервере, разные соединения/БД):

```
        изменения (INSERT/UPDATE/DELETE)
             │  триггеры fn_rep_log
             ▼
   ┌─────────────────────┐
   │  hospital (основная) │  rep_changes: id, table, op, row_id, payload(JSONB), applied
   └─────────────────────┘
             │  agent читает pending (applied=false)
             │  upsert / delete в подписчиках
             ▼
   ┌───────────────────┐  ┌───────────────────┐
   │ hospital_sub1      │  │ hospital_sub2      │   (копии БД, без триггеров)
   └───────────────────┘  └───────────────────┘
```

- `01_replication_structure.sql` — журнал `rep_changes` + триггеры на 11 бизнес-таблицах основной БД.
- `setup_subscribers.sh` — создаёт 2 подписчика: структура = структуре основной, **начальный снимок** всех данных.
- `replication_agent.py` — агент: берёт неприменённые изменения, применяет в каждом подписчике
  (upsert с `ON CONFLICT (id) DO UPDATE`, delete — `DELETE`), помечает `applied=TRUE`.
  Идемпотентен — повторный запуск безопасен.

**Вариант 1 — запуск вручную:**
```bash
./run_replication.sh
# Агент репликации: 4 изм. -> hospital_sub1, hospital_sub2
#   hospital_sub1: применено 4
#   hospital_sub2: применено 4
# Агент репликации: изменения помечены как применённые.
```

**Вариант 2 — автоматически по расписанию (каждые 3 минуты):**
```bash
./install_cron.sh
# crontab: */3 * * * * /home/ker/bd_project/work2_replication/run_replication.sh >> .../replication_cron.log 2>&1
```
Проверено: в main добавлен пациент (id=17) → без ручного запуска через <3 минут
появился в обоих подписчиках (лог `replication_cron.log`: «Агент репликации: 1 изм. ...»).

**Демонстрация (выполнено):**
| Изменение в main | Результат в sub1/sub2 |
|---|---|
| INSERT пациента «Дмитрий Крылов» (id=16) | появился в обеих БД |
| UPDATE оклада врача (85000 → 100000) | оклад = 100000 |
| `pr_soft_delete('rooms', 5)` (палата 105) | `active = 0` |
| HARD DELETE смены (id=70) | строка удалена |

## Задача 2. Слияние 3 тестовых БД в 1 общую

3 независимые БД `merge_src1/2/3` (таблица `products(id, product, price, city)` +
свой журнал `rep_changes` с триггером). В каждую можно добавлять/модифицировать/удалять.
Слияние — **только при ручном запуске** `merge_agent.py` → `merge_common`.
Разрешение конфликтов: **last-write-wins по `updated_at`**
(`ON CONFLICT (id) DO UPDATE ... WHERE products.updated_at <= EXCLUDED.updated_at`),
позиция по каждому источнику хранится в `merge_log`.

**Демонстрация (выполнено):**
- начально: 3 товара в каждой БД (id 1-3, 4-6, 7-9);
- изменения: src1 — UPDATE цены (id=2), DELETE (id=3), 2×INSERT (id=10, 12);
  src2 — UPDATE города (id=5), 2×INSERT (id=11, 12); src3 — UPDATE цены (id=7);
- запуск: `python3 merge_agent.py` → «всего 17 изм. -> merge_common»;
- результат в `merge_common`: 11 товаров;
  - id=2 цена 1350 (обновлено), id=3 удалён, id=5 город «Москва», id=7 цена 30000;
  - **конфликт id=12** (оба источника вставили «Повербанк 20000»): победил
    более поздний (2900.00, Санкт-Петербург, updated_at 15:00:40.31 > 15:00:28).

## Команды (полный прогон)

```bash
cd /home/ker/bd_project/work2_replication

# полная демонстрация (включая ожидание cron ~3.5 мин)
./demo_work2.sh

# или по частям:
bash ../work1_hospital/run_all.sh          # основная БД (с нуля)
./setup_subscribers.sh                     # подписчики + снимок
# ... изменения в main (см. демо) ...
./run_replication.sh                       # ВАРИАНТ 1: вручную
./install_cron.sh                          # ВАРИАНТ 2: cron каждые 3 мин

./merge_setup.sh                           # 3 тестовые БД + merge_common
# ... изменения в merge_src1/2/3 (см. демо) ...
python3 merge_agent.py                     # СЛИЯНИЕ (вручную)

# проверки:
psql -h 127.0.0.1 -U postgres -d hospital_sub1 -c "SELECT count(*) FROM patients;"
psql -h 127.0.0.1 -U postgres -d merge_common -c "SELECT * FROM products ORDER BY id;"
```

## Файлы

| Файл | Назначение |
|---|---|
| 01_replication_structure.sql | журнал rep_changes + триггеры (основная БД) |
| setup_subscribers.sh | создание hospital_sub1/2 + начальный снимок |
| replication_agent.py | агент репликации |
| run_replication.sh | вариант 1: ручной запуск |
| install_cron.sh | вариант 2: расписание (каждые 3 минуты) |
| merge_structure.sql | структура тестовых БД слияния |
| merge_setup.sh | создание merge_src1/2/3 + merge_common + данные |
| merge_agent.py | агент слияния (ручной запуск, LWW) |
| demo_work2.sh | полный демо-прогон |
