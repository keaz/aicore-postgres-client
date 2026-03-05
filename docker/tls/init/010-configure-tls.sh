#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${PGDATA:-}" ]]; then
  echo "PGDATA is not set" >&2
  exit 1
fi

cp /tls-source/server.crt "$PGDATA/server.crt"
cp /tls-source/server.key "$PGDATA/server.key"
cp /tls-source/ca.crt "$PGDATA/ca.crt"

chmod 644 "$PGDATA/server.crt"
chmod 600 "$PGDATA/server.key"
chmod 644 "$PGDATA/ca.crt"

cat > "$PGDATA/pg_hba.tls.conf" <<'HBA'
local all all trust
hostnossl all all 0.0.0.0/0 reject
hostnossl all all ::/0 reject
hostssl all all 0.0.0.0/0 trust
hostssl all all ::/0 trust
HBA

chmod 600 "$PGDATA/pg_hba.tls.conf"

cat >> "$PGDATA/postgresql.conf" <<'CONF'
ssl = on
ssl_cert_file = 'server.crt'
ssl_key_file = 'server.key'
hba_file = '/var/lib/postgresql/data/pg_hba.tls.conf'
log_connections = on
log_disconnections = on
CONF
