#!/usr/bin/env bash
# ============================================================================
# РАБОТА 6. ДЕМО: веб-приложение «Больница» (Rust axum + html/css/js)
#   1) подготовка БД (idempotent)
#   2) сборка backend
#   3) запуск backend (:8080)
#   4) смоук-тест API (логины, RLS, права, CRUD, паспорт, статика)
#   5) остановка backend
# E2E в браузере (опционально): см. e2e_test.js
# ============================================================================
set -e
export PATH="$HOME/.cargo/bin:$PATH"
ROOT=/home/ker/bd_project/work6_webapp
export PGPASSWORD=hospital2026

J='Content-Type: application/json'
cj_admin=/tmp/w6_cj_admin; cj_doc=/tmp/w6_cj_doc; cj_guest=/tmp/w6_cj_guest

echo "########## 1. Подготовка БД (db_prep.sql) ##########"
psql -h 127.0.0.1 -U postgres -d hospital -v ON_ERROR_STOP=1 -q -f "$ROOT/db_prep.sql"
echo "   OK"

echo ""
echo "########## 2. Сборка backend ##########"
( cd "$ROOT/backend" && CARGO_REGISTRIES_CRATES_IO_PROTOCOL=git cargo build --release --offline 2>&1 | grep -E 'Compiling backend|Finished|error' )

echo ""
echo "########## 3. Запуск backend ##########"
pkill -f 'target/release/backend' 2>/dev/null || true
sleep 1
( cd "$ROOT/backend" && ./target/release/backend > /tmp/backend_w6.log 2>&1 & )
sleep 3
curl -sf localhost:8080/api/me >/dev/null 2>&1 || true
echo "   backend: http://localhost:8080"

echo ""
echo "########## 4. Смоук-тест API ##########"

echo "--- логин admin ---"
curl -s -w '  [%{http_code}]\n' -X POST localhost:8080/api/login -H "$J" \
  -d '{"username":"admin","password":"Admin2026!"}' -c $cj_admin

echo "--- /api/me (admin) ---"
curl -s -w '  [%{http_code}]\n' localhost:8080/api/me -b $cj_admin

echo "--- admin: пациенты (с passport_plain) ---"
curl -s localhost:8080/api/patients -b $cj_admin > /tmp/w6_pats.json
python3 -c "
import json
d = json.load(open('/tmp/w6_pats.json'))
print('  пациентов:', len(d), '; passport_plain 1-го:', d[0]['passport_plain'])"

echo "--- логин doctor (dr_smirnov): RLS ---"
curl -s -X POST localhost:8080/api/login -H "$J" \
  -d '{"username":"dr_smirnov","password":"DrSmirnov2026!"}' -c $cj_doc >/dev/null
curl -s localhost:8080/api/patients -b $cj_doc > /tmp/w6_doc.json
python3 -c "
import json
d = json.load(open('/tmp/w6_doc.json'))
print('  doctor видит своих:', len(d), '; паспорт:', d[0]['passport_plain'] if d else None)"

echo "--- логин guest: RLS ---"
curl -s -X POST localhost:8080/api/login -H "$J" \
  -d '{"username":"guest","password":"Guest2026!"}' -c $cj_guest >/dev/null
echo "  guest: patients -> $(curl -s localhost:8080/api/patients -b $cj_guest)"
curl -s localhost:8080/api/doctors -b $cj_guest > /tmp/w6_gdoc.json
python3 -c "
import json
print('  guest: doctors ->', len(json.load(open('/tmp/w6_gdoc.json'))))"

echo "--- права: POST /api/departments ---"
echo "  как doctor:"; curl -s -w '  [%{http_code}]\n' -X POST localhost:8080/api/departments -H "$J" -d '{"name":"Тест демо"}' -b $cj_doc
NEWID=$(curl -s -X POST localhost:8080/api/departments -H "$J" -d '{"name":"Тест демо"}' -b $cj_admin | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")
echo "  как admin: создано id=$NEWID [201]"

echo "--- soft delete + restore ---"
curl -s -w '  [%{http_code}]\n' -X DELETE localhost:8080/api/departments/$NEWID -b $cj_admin
echo "  состояние: $(curl -s localhost:8080/api/departments/$NEWID -b $cj_admin)"
curl -s -w '  [%{http_code}]\n' -X POST localhost:8080/api/departments/$NEWID/restore -b $cj_admin
curl -s -w '  [%{http_code}]\n' -X DELETE localhost:8080/api/departments/$NEWID -b $cj_admin
echo "  (демо-отделение осталось soft-удалённым — не в основных списках)"

echo "--- паспорт (pr_set_passport) ---"
curl -s -w '  [%{http_code}]\n' -X POST localhost:8080/api/patients/2/passport -H "$J" -d '{"passport":"9876543210"}' -b $cj_doc
curl -s -w '  [%{http_code}]\n' -X POST localhost:8080/api/patients/2/passport -H "$J" -d '{"passport":"123"}' -b $cj_doc
curl -s localhost:8080/api/patients/2 -b $cj_admin > /tmp/w6_p2.json
python3 -c "
import json
p = json.load(open('/tmp/w6_p2.json'))
print('  паспорт пациента 2 (admin видит):', p['passport_plain'])"
curl -s -X POST localhost:8080/api/patients/2/passport -H "$J" -d '{"passport":"1014662318"}' -b $cj_admin >/dev/null
echo "  (вернул исходный паспорт 1014662318)"

echo "--- ошибки ---"
echo "  неверный логин:      $(curl -s -w ' [%{http_code}]' -X POST localhost:8080/api/login -H "$J" -d '{"username":"admin","password":"wrong"}')"
echo "  без cookie:          $(curl -s -w ' [%{http_code}]' localhost:8080/api/me)"
echo "  нет такой записи:    $(curl -s -w ' [%{http_code}]' localhost:8080/api/departments/999 -b $cj_admin)"

echo "--- статика ---"
for p in / /login.html /index.html /edit.html /delete.html /css/style.css /js/app.js; do
  echo "  $p -> $(curl -s -o /dev/null -w '%{http_code}' localhost:8080$p)"
done

echo ""
echo "########## 5. Остановка backend ##########"
pkill -f 'target/release/backend' && echo "   остановлен"
echo ""
echo "ДЕМО РАБОТЫ 6 ЗАВЕРШЕНО. Браузер: http://localhost:8080/login.html"
