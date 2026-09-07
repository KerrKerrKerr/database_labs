#!/usr/bin/env bash
# РАБОТА 2. ВАРИАНТ 1: запуск агента репликации ВРУЧНУЮ.
# Все изменения основной БД переносятся в hospital_sub1 и hospital_sub2.
set -eu
DIR="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$DIR/replication_agent.py"
