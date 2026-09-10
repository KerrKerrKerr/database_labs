#!/usr/bin/env bash
# ============================================================================
# РАБОТА 3. TDE (Transparent Data Encryption) — расширение pg_tde (Percona)
# Шифрует ЦЕЛЫЕ ТАБЛИЦЫ на уровне storage manager (AES-256):
#   - на диске — только шифртекст,
#   - в SQL данные прозрачны (шифр/дешифр внутри ядра PG),
#   - ключ — в keyring-файле (key provider), главный ключ — principal key.
# Шифруем: patients (паспорта) и users (пароли).
# ============================================================================
set -eu
H=127.0.0.1
KEYRING_DIR=/var/lib/postgresql/tde
KEYRING_FILE=$KEYRING_DIR/keyring.file
PROVIDER=hospital-file-vault
PKEY=hospital-master-key

# 1) pg_tde в shared_preload_libraries (нужен рестарт при смене)
CURRENT=$(PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -tAc \
    "SELECT setting FROM pg_settings WHERE name='shared_preload_libraries';")
if ! echo "$CURRENT" | grep -qw pg_tde; then
    echo "== Добавляю pg_tde в shared_preload_libraries (было: $CURRENT)"
    PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -c \
        "ALTER SYSTEM SET shared_preload_libraries = '$CURRENT, pg_tde';"
    echo true | sudo -S systemctl restart postgresql
    sleep 3
    PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -tAc \
        "SELECT 'shared_preload_libraries: '||setting FROM pg_settings WHERE name='shared_preload_libraries';"
fi

# 2) Каталог + keyring-файл (ключи pg_tde)
echo true | sudo -S bash -c "mkdir -p $KEYRING_DIR && chown postgres:postgres $KEYRING_DIR && chmod 700 $KEYRING_DIR"

# 3) Расширение + key provider + principal key (идемпотентно)
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital <<'EOF'
CREATE EXTENSION IF NOT EXISTS pg_tde;
EOF
# key provider (если ещё нет)
if ! PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -tAc \
     "SELECT provider_name FROM pg_tde_list_all_key_providers();" 2>/dev/null | grep -q "$PROVIDER"; then
    PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -c \
        "SELECT pg_tde_add_key_provider_file('$PROVIDER', '$KEYRING_FILE');"
fi
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -v ON_ERROR_STOP=0 <<EOF
DO \$\$
BEGIN
    PERFORM pg_tde_set_principal_key('$PKEY', '$PROVIDER');
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'principal key уже настроен: %', SQLERRM;
END \$\$;
EOF

# 4) Шифрование таблиц (idempotent: меняем AM, если ещё heap)
for T in patients users; do
    AM=$(PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -tAc \
        "SELECT am.amname FROM pg_class c JOIN pg_am am ON c.relam=am.oid WHERE c.relname='$T';")
    if [ "$AM" != "tde_heap_basic" ]; then
        echo "== Шифрую таблицу $T (было: $AM -> tde_heap_basic)"
        PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -c \
            "ALTER TABLE $T SET access method tde_heap_basic;"
    fi
done

echo ""
echo "== Результат: TDE-статус таблиц =="
PGPASSWORD=hospital2026 psql -h "$H" -U postgres -d hospital -c \
    "SELECT c.relname AS таблица, am.amname AS access_method,
            pg_tde_is_encrypted(c.relname::text) AS зашифрована
     FROM pg_class c JOIN pg_am am ON c.relam=am.oid
     WHERE c.relname IN ('patients','users') ORDER BY 1;"
echo "Keyring: $KEYRING_FILE (читает только postgres)"
