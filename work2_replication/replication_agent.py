#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
РАБОТА 2. АГЕНТ РЕПЛИКАЦИИ.
Переносит не применённые изменения из журнала rep_changes основной БД (hospital)
в БД подписчиков (hospital_sub1, hospital_sub2) и помечает их применёнными.

Запуск:
  Вариант 1 (вручную):   ./run_replication.sh
  Вариант 2 (расписание): install_cron.sh  (каждые 3 минуты)
"""
import json
import os
import subprocess
import sys

PG_HOST = os.environ.get("PG_HOST", "127.0.0.1")
PG_PORT = os.environ.get("PG_PORT", "5432")
PG_USER = os.environ.get("PG_USER", "postgres")
PG_PASSWORD = os.environ.get("PG_PASSWORD", "hospital2026")
MAIN_DB = "hospital"
SUBS = ["hospital_sub1", "hospital_sub2"]
BUSINESS_TABLES = [
    "departments", "specializations", "doctors", "staff", "patients",
    "diseases", "patient_diagnoses", "rooms", "patient_stays",
    "work_schedule", "users",
]


def psql(db, sql, tuples=True):
    args = ["psql", "-h", PG_HOST, "-p", PG_PORT, "-U", PG_USER, "-d", db]
    if tuples:
        args += ["-tA", "-v", "ON_ERROR_STOP=1"]
    args += ["-c", sql]
    env = dict(os.environ, PGPASSWORD=PG_PASSWORD)
    r = subprocess.run(args, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"psql({db}) failed: {r.stderr.strip()}")
    return r.stdout


def fetch_pending():
    """Вернёт список изменений из журнала (JSON-массив) в порядке id."""
    out = psql(MAIN_DB,
               "SELECT coalesce(json_agg(json_build_object("
               "'id', id, 'table_name', table_name, 'operation', operation, "
               "'row_id', row_id, 'payload', payload) ORDER BY id), '[]'::json) "
               "FROM rep_changes WHERE NOT applied;")
    return json.loads(out.strip() or "[]")


_COL_CACHE = {}


def table_cols(db, table):
    """Реальные колонки таблицы в БД подписчика (кэш)."""
    key = (db, table)
    if key not in _COL_CACHE:
        out = psql(db, f"SELECT column_name FROM information_schema.columns WHERE table_name = '{table}';")
        _COL_CACHE[key] = [c for c in out.splitlines() if c.strip()]
    return _COL_CACHE[key]


def sql_literal(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float)):
        return str(v)
    s = str(v).replace("'", "''")
    return f"'{s}'"


def apply_change(sub_db, ch):
    t = ch["table_name"]
    if t not in BUSINESS_TABLES:
        return 0
    payload = ch["payload"]
    op = ch["operation"]
    if op == "DELETE":
        psql(sub_db, f"DELETE FROM {t} WHERE id = {int(ch['row_id'])};")
        return 1
    # INSERT / UPDATE -> upsert (idempotent).
    # Колонки фильтруем по реальному списку таблицы подписчика: если в основную
    # БД добавили новую колонку (например passport_number — Работа 3), а в
    # подписчике её ещё нет, агент не падает, а переносит известные колонки.
    existing = set(table_cols(sub_db, t))
    cols = [c for c in payload.keys() if c in existing]
    vals = ", ".join(sql_literal(payload[c]) for c in cols)
    sets = ", ".join(f"{c}=EXCLUDED.{c}" for c in cols if c != "id")
    sql = (f"INSERT INTO {t} ({', '.join(cols)}) OVERRIDING SYSTEM VALUE "
           f"VALUES ({vals}) ON CONFLICT (id) DO UPDATE SET {sets};")
    psql(sub_db, sql)
    return 1


def mark_applied(ids):
    if not ids:
        return
    idlist = ",".join(str(int(i)) for i in ids)
    psql(MAIN_DB, f"UPDATE rep_changes SET applied = TRUE WHERE id IN ({idlist});")


def main():
    pending = fetch_pending()
    if not pending:
        print("Агент репликации: нет новых изменений.")
        return
    print(f"Агент репликации: {len(pending)} изм. -> {', '.join(SUBS)}")
    for sub in SUBS:
        n = 0
        for ch in pending:
            n += apply_change(sub, ch)
        print(f"  {sub}: применено {n}")
    mark_applied([ch["id"] for ch in pending])
    print("Агент репликации: изменения помечены как применённые.")


if __name__ == "__main__":
    main()
