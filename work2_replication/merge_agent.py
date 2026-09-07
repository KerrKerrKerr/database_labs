#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
РАБОТА 2. ЗАДАНИЕ 2. АГЕНТ СЛИЯНИЯ (запуск ТОЛЬКО вручную).
Переносит все изменения из 3 тестовых БД (merge_src1/2/3) в общую
БД merge_common. Разрешение конфликтов: «последний писавший выигрывает»
(по updated_at записи в общем каталоге).
"""
import json
import os
import subprocess

PG_HOST = os.environ.get("PG_HOST", "127.0.0.1")
PG_PORT = os.environ.get("PG_PORT", "5432")
PG_USER = os.environ.get("PG_USER", "postgres")
PG_PASSWORD = os.environ.get("PG_PASSWORD", "hospital2026")
SRCS = ["merge_src1", "merge_src2", "merge_src3"]
COMMON = "merge_common"


def psql(db, sql):
    args = ["psql", "-h", PG_HOST, "-p", PG_PORT, "-U", PG_USER, "-d", db,
            "-tA", "-v", "ON_ERROR_STOP=1", "-c", sql]
    env = dict(os.environ, PGPASSWORD=PG_PASSWORD)
    r = subprocess.run(args, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"psql({db}) failed: {r.stderr.strip()}")
    return r.stdout


def sql_literal(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float)):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


def get_last(src):
    out = psql(COMMON, f"SELECT last_change_id FROM merge_log WHERE src_db='{src}';")
    return int(out.strip() or 0)


def fetch_changes(src, last):
    out = psql(src,
               "SELECT coalesce(json_agg(json_build_object("
               "'id', id, 'operation', operation, 'row_id', row_id, "
               "'payload', payload, 'created_at', created_at) ORDER BY id), '[]'::json) "
               "FROM rep_changes WHERE id > " + str(last) + ";")
    return json.loads(out.strip() or "[]")


def apply(ch):
    op, p = ch["operation"], ch["payload"]
    if op == "DELETE":
        psql(COMMON, f"DELETE FROM products WHERE id = {int(ch['row_id'])};")
        return
    cols = ", ".join(p.keys())
    vals = ", ".join(sql_literal(p[c]) for c in p)
    # LWW: обновляем, только если новая запись не старше существующей
    psql(COMMON,
         f"INSERT INTO products ({cols}) VALUES ({vals}) "
         "ON CONFLICT (id) DO UPDATE SET "
         "product=EXCLUDED.product, price=EXCLUDED.price, city=EXCLUDED.city, "
         "updated_at=EXCLUDED.updated_at "
         "WHERE products.updated_at <= EXCLUDED.updated_at;")


def main():
    total = 0
    for src in SRCS:
        last = get_last(src)
        changes = fetch_changes(src, last)
        for ch in changes:
            apply(ch)
        if changes:
            new_last = max(int(ch["id"]) for ch in changes)
            psql(COMMON,
                 f"INSERT INTO merge_log (src_db, last_change_id) VALUES ('{src}', {new_last}) "
                 "ON CONFLICT (src_db) DO UPDATE SET last_change_id = "
                 "EXCLUDED.last_change_id;")
        print(f"{src}: применено {len(changes)} изм. (последний id={last if not changes else new_last})")
        total += len(changes)
    print(f"Слияние завершено: всего {total} изм. -> {COMMON}")


if __name__ == "__main__":
    main()
