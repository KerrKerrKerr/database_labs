#!/usr/bin/env bash
# ============================================================================
# РАБОТА 1. БД «БОЛЬНИЦА» — САМОПРОВЕРКА (НЕДЕСТРУКТИВНО)
#
# Проверяет всё задание Работы 1 на живом стенде и восстанавливает за собой
# все изменения (soft delete/restore, тестовая сессия):
#   1. структура: 12 таблиц + счётчики
#   2. авторизация/роли: RLS (врач — свои, пациент — себя, гость — только
#      doctors/departments), audit_log закрыт для врача
#   3. аудит: DML-триггеры (old/new JSONB), CONNECT через pg_cron (1/мин),
#      pg_cron в норме
#   4. защита: bcrypt-пароли, политика паролей, fn_check_login,
#      запрет жёсткого DELETE, pr_soft_delete/pr_restore
#   5. бэкапы: 07_backup.sh (только админ) + cron
#
# Использование:  bash check_work1.sh
# Длительность:   ~3.5 минуты (живая проверка pg_cron)
# ============================================================================
set -u
H="${PG_HOST:-127.0.0.1}"
PW=hospital2026
DIR="$(cd "$(dirname "$0")" && pwd)"
PASS=0; FAIL=0

ok()  { echo "  OK   $1"; PASS=$((PASS+1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL+1)); }
eq()  { # имя, ожидание, факт
  if [ "$2" = "$3" ]; then ok "$1 [= $3]"; else bad "$1: ожидалось [$2], получено [$3]"; fi
}
ASp() { PGPASSWORD="$PW" psql -h "$H" -U postgres -d hospital -tAc "$1" 2>&1; }
AS()  { PGPASSWORD="$PW" psql -h "$H" -U "$1" -d hospital -tAc "$2" 2>&1; }

echo "== 1. СТРУКТУРА И ДАННЫЕ =="
for t in departments specializations doctors staff patients diseases \
         patient_diagnoses rooms patient_stays work_schedule users audit_log; do
  c=$(ASp "SELECT count(*) FROM $t;")
  case "$c" in
    [0-9]*) ok "таблица $t (строк: $c)";;
    *) bad "таблица $t: $c";;
  esac
done

echo "== 2. АВТОРИЗАЦИЯ И РОЛИ (RLS) =="
PAT_TOTAL=$(ASp "SELECT count(*) FROM patients;")
DOC_TOTAL=$(ASp "SELECT count(*) FROM doctors;")
eq "admin (BYPASSRLS) видит ВСЕХ пациентов" "$PAT_TOTAL" "$(AS admin "SELECT count(*) FROM patients;")"

for u in dr_smirnov dr_ivanova dr_kuznetsov; do
  exp=$(ASp "SELECT count(*) FROM patients WHERE doctor_id = (SELECT doctor_id FROM users WHERE username='$u' AND active=1);")
  got=$(AS "$u" "SELECT count(*) FROM patients;")
  eq "$u: свои пациенты" "$exp" "$got"
  MINE=$(ASp "SELECT doctor_id FROM users WHERE username='$u';")
  alien=$(AS "$u" "SELECT count(*) FROM patients WHERE doctor_id <> $MINE;")
  eq "$u: чужие пациенты невидимы (doctor_id <> $MINE)" "0" "$alien"
done

PID_PIVANOV=$(ASp "SELECT patient_id FROM users WHERE username='p_ivanov';")
eq "p_ivanov: видит себя (1)" "1" "$(AS p_ivanov "SELECT count(*) FROM patients;")"
eq "p_ivanov: видит именно себя (id=$PID_PIVANOV)" "$PID_PIVANOV" "$(AS p_ivanov "SELECT id FROM patients;")"

eq "guest: пациенты = 0" "0" "$(AS guest "SELECT count(*) FROM patients;")"
eq "guest: врачи = $DOC_TOTAL (только doctors открыты)" "$DOC_TOTAL" "$(AS guest "SELECT count(*) FROM doctors;")"

DENIED=$(AS dr_smirnov "SELECT count(*) FROM audit_log;")
case "$DENIED" in
  *permission\ denied*) ok "врачу закрыт audit_log (permission denied)";;
  *) bad "audit_log для врача: $DENIED";;
esac

echo "== 3. АУДИТ =="
echo "  ...DML-триггер: soft delete/restore пациента 16 (с возвратом)..."
ASp "SELECT active FROM patients WHERE id=16;" >/dev/null || { bad "нет пациента id=16 для теста"; }
A1=$(ASp "SELECT max(id) FROM audit_log;")
PGPASSWORD="$PW" psql -h "$H" -U admin -d hospital -qc "CALL pr_soft_delete('patients', 16);" >/dev/null
PGPASSWORD="$PW" psql -h "$H" -U admin -d hospital -qc "CALL pr_restore('patients', 16);" >/dev/null
N=$(ASp "SELECT count(*) FROM audit_log WHERE id > $A1 AND table_name='patients' AND record_id=16 AND action='UPDATE' AND old_data IS NOT NULL AND new_data IS NOT NULL;")
eq "аудит записал 2 UPDATE (delete+restore) со старыми/новыми данными" "2" "$N"
eq "пациент 16 возвращён (active=1)" "1" "$(ASp "SELECT active FROM patients WHERE id=16;")"

echo "  ...pg_cron: живая фиксация CONNECT (ожидание ~80 c)..."
A2=$(ASp "SELECT max(id) FROM audit_log;")
( PGPASSWORD="$PW" psql -h "$H" -U p_ivanov -d hospital -qc "SELECT pg_sleep(70);" >/dev/null 2>&1 ) &
SLPID=$!
sleep 80
C=$(ASp "SELECT count(*) FROM audit_log WHERE id > $A2 AND action='CONNECT' AND user_name='p_ivanov';")
eq "CONNECT p_ivanov зафиксирован pg_cron (1/мин)" "1" "$C"
wait $SLPID 2>/dev/null
echo "  ...ожидание очистки audit_sessions (~70 c)..."
sleep 70
# в audit_sessions могут остаться живые сессии (например, пул подключений
# web-backend) — сравняем с pg_stat_activity: тестовая сессия должна исчезнуть
LIVE=$(ASp "SELECT count(*) FROM pg_stat_activity WHERE usename='p_ivanov' AND datname='hospital';")
S=$(ASp "SELECT count(*) FROM audit_sessions WHERE user_name='p_ivanov';")
if [ "$S" -le "$LIVE" ] 2>/dev/null; then
  ok "тестовая сессия p_ivanov убрана из audit_sessions (осталось $S = живых $LIVE)"
else
  bad "audit_sessions: строк p_ivanov=$S > живых сессий $LIVE"
fi

CRONBAD=$(ASp "SELECT count(*) FROM cron.job_run_details WHERE start_time > now() - interval '10 minutes' AND status <> 'succeeded';")
eq "pg_cron: последние 10 минут — все задачи succeeded" "0" "$CRONBAD"

echo "== 4. ЗАЩИТА =="
L1=$(ASp "SELECT * FROM fn_check_login('dr_smirnov','DrSmirnov2026!');")
eq "fn_check_login: верный пароль" "t|OK" "$L1"
L2=$(ASp "SELECT * FROM fn_check_login('dr_smirnov','WrongPass1!');")
case "$L2" in f\|*) ok "fn_check_login: неверный пароль отклонён [= $L2]";; *) bad "fn_check_login неверный пароль: $L2";; esac

S1=$(ASp "SELECT fn_check_password_strength('123');")
case "$S1" in *"слишком короткий"*) ok "политика паролей: '123' отклонена (короткий)";; *) bad "политика паролей '123': $S1";; esac
S2=$(ASp "SELECT fn_check_password_strength('MyStr0ng!');")
eq "политика паролей: 'MyStr0ng!' допущен" "t" "$S2"

BC=$(ASp "SELECT count(*) FROM users WHERE password_hash LIKE '\$2%';")
eq "все 7 паролей в users — bcrypt (\$2...)" "7" "$BC"

STAFF_BEFORE=$(ASp "SELECT count(*) FROM staff;")
DEL=$(AS admin "DELETE FROM staff WHERE id=1;")
case "$DEL" in
  ERROR*) ok "жёсткий DELETE пойман триггером: $(echo "$DEL" | head -1)";;
  *) bad "жёсткий DELETE не пойман: $DEL";;
esac
eq "столбцы staff не тронуты ($STAFF_BEFORE)" "$STAFF_BEFORE" "$(ASp "SELECT count(*) FROM staff;")"

EXP=$(ASp "SELECT count(*) FROM fn_users_with_expired_passwords();")
case "$EXP" in [0-9]*) ok "fn_users_with_expired_passwords работает (просрочено: $EXP)";; *) bad "fn_users_with_expired_passwords: $EXP";; esac

echo "== 5. БЭКАПЫ =="
LATEST_BEFORE=$(ls -1 "$DIR/../backups/"*.dump 2>/dev/null | sort | tail -1)
OUT=$(bash "$DIR/07_backup.sh" hospital 2>&1)
NEW=$(ls -1 "$DIR/../backups/"*.dump 2>/dev/null | sort | tail -1)
if [ -n "$NEW" ] && [ "$NEW" != "$LATEST_BEFORE" ] && [ -s "$NEW" ]; then
  ok "бэкап создан: $(basename "$NEW") ($(du -h "$NEW" | cut -f1))"
else
  bad "бэкап не создан: $OUT"
fi
CRON1=$(crontab -l 2>/dev/null | grep -c "07_backup.sh")
eq "cron: ежедневный бэкап 03:00 установлен" "1" "$CRON1"
CRON2=$(crontab -l 2>/dev/null | grep -c "run_replication.sh")
eq "cron: репликация (Работа 2) каждые 3 мин установлена" "1" "$CRON2"

echo
echo "=================================================="
echo " ИТОГО: OK=$PASS  FAIL=$FAIL"
[ $FAIL -eq 0 ] && echo " ВСЕ ПРОВЕРКИ РАБОТЫ 1 ПРОЙДЕНЫ" || echo " ЕСТЬ ПРОВАЛЫ — см. выше"
echo "=================================================="
exit $FAIL
