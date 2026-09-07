#!/usr/bin/env bash
# ============================================================================
# РАБОТА 2. ДЕМОСТРАЦИЯ (полный прогон).
#   Часть 1. Репликация: 2 подписчика (вручную + по расписанию)
#   Часть 2. Слияние 3 тестовых БД в 1 общую
# ============================================================================
set -eu
DIR="$(cd "$(dirname "$0")" && pwd)"
W1="$DIR/../work1_hospital"
H=127.0.0.1
P() { PGPASSWORD="${PG_PASSWORD:-hospital2026}" psql -h "$H" -U postgres -d "$1" -c "$2"; }
PS() { PGPASSWORD="${PG_PASSWORD:-hospital2026}" psql -h "$H" -U postgres -d "$1" -tAc "$2"; }

banner() { echo ""; echo "=================================================================="; echo "  $1"; echo "=================================================================="; }

banner "ЧАСТЬ 1. Репликация hospital -> hospital_sub1, hospital_sub2"
echo "--- 1.1. Основная БД + подписчики (снимок данных)"
bash "$W1/run_all.sh" | tail -3
bash "$DIR/setup_subscribers.sh" | grep -vE 'NOTICE|skipping'

banner "1.2. Изменения в ОСНОВНОЙ БД"
PGPASSWORD=Admin2026! psql -h "$H" -U admin -d hospital <<'EOF'
INSERT INTO patients (first_name, last_name, middle_name, birth_date, phone, doctor_id)
VALUES ('Дмитрий', 'Крылов', 'Андреевич', '1991-07-19', '+7-911-300-0016', 2)
RETURNING 'ДОБАВЛЕНО: пациент id='||id;
UPDATE doctors SET salary = 100000 WHERE id = 1;
CALL pr_soft_delete('rooms', 5);
EOF
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital <<'EOF'
ALTER TABLE work_schedule DISABLE TRIGGER trg_no_delete_schedule;
DELETE FROM work_schedule WHERE id = 70;
ALTER TABLE work_schedule ENABLE TRIGGER trg_no_delete_schedule;
EOF
PS hospital "SELECT 'Журнал репликации (pending): '||count(*) FROM rep_changes WHERE NOT applied;"

banner "1.3. ВАРИАНТ 1: агент запускается ВРУЧНУЮ"
"$DIR/run_replication.sh"
PS hospital_sub1 "SELECT 'sub1: пациентов '||count(*)||' (было 15)' FROM patients;"
PS hospital_sub1 "SELECT 'sub1: salary врача 1 = '||salary FROM doctors WHERE id=1;"
PS hospital_sub1 "SELECT 'sub1: палата 105 active='||active FROM rooms WHERE id=5;"
PS hospital_sub2 "SELECT 'sub2: пациентов '||count(*) FROM patients;"

banner "1.4. ВАРИАНТ 2: агент по расписанию (каждые 3 минуты)"
"$DIR/install_cron.sh"
PGPASSWORD=Admin2026! psql -h "$H" -U admin -d hospital -c \
  "INSERT INTO patients (first_name, last_name, middle_name, birth_date, phone, doctor_id)
   VALUES ('Ольга', 'Титова', 'Романовна', '1984-03-05', '+7-911-300-0017', 3)
   RETURNING 'Изменение в main: пациент id='||id;"
echo "Ждём отработки cron (до 3,5 минут)..."
sleep 210
PS hospital_sub1 "SELECT 'sub1 АВТОМАТИЧЕСКИ: пациентов '||count(*) FROM patients;"
tail -3 "$DIR/replication_cron.log" 2>/dev/null || true

banner "ЧАСТЬ 2. Слияние 3 тестовых БД -> merge_common"
bash "$DIR/merge_setup.sh" | grep -vE 'NOTICE|skipping'
echo "--- 2.1. Изменения в тестовых БД"
PS merge_src1 "UPDATE products SET price = 1350.00 WHERE id = 2;" >/dev/null
PS merge_src1 "DELETE FROM products WHERE id = 3;" >/dev/null
PS merge_src1 "INSERT INTO products (id, product, price, city) VALUES (10, 'HUB USB-C', 3000.00, 'Москва');" >/dev/null
PS merge_src1 "INSERT INTO products (id, product, price, city) VALUES (12, 'Повербанк 20000', 2500.00, 'Москва');" >/dev/null
sleep 1
PS merge_src2 "UPDATE products SET city = 'Москва' WHERE id = 5;" >/dev/null
PS merge_src2 "INSERT INTO products (id, product, price, city) VALUES (11, 'SSD внешний 1TB', 12000.00, 'Санкт-Петербург');" >/dev/null
PS merge_src2 "INSERT INTO products (id, product, price, city) VALUES (12, 'Повербанк 20000', 2900.00, 'Санкт-Петербург');" >/dev/null
sleep 1
PS merge_src3 "UPDATE products SET price = 30000.00 WHERE id = 7;" >/dev/null
for d in merge_src1 merge_src2 merge_src3; do
    echo "   $d: изменений в журнале: $(PS $d 'SELECT count(*) FROM rep_changes;')"
done

banner "2.2. СЛИЯНИЕ (ручной запуск merge-агента)"
python3 "$DIR/merge_agent.py"
P merge_common "SELECT id, product, price, city FROM products ORDER BY id;"
P merge_common "SELECT src_db, last_change_id FROM merge_log ORDER BY src_db;"
echo ""
echo "Демо завершено."
