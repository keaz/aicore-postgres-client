#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CERT_DIR="${CERT_DIR:-$ROOT/docker/tls/certs}"
FORCE="${FORCE:-0}"

mkdir -p "$CERT_DIR"

if [[ "$FORCE" != "1" ]] && [[ -f "$CERT_DIR/ca.crt" ]] && [[ -f "$CERT_DIR/server.crt" ]] && [[ -f "$CERT_DIR/server.key" ]]; then
  echo "TLS certs already present in $CERT_DIR"
  exit 0
fi

cat > "$CERT_DIR/server-openssl.cnf" <<'OPENSSL'
[ req ]
default_bits       = 2048
distinguished_name = req_distinguished_name
req_extensions     = v3_req
prompt             = no

[ req_distinguished_name ]
CN = localhost

[ v3_req ]
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[ alt_names ]
DNS.1 = localhost
DNS.2 = postgres
OPENSSL

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$CERT_DIR/ca.key" \
  -out "$CERT_DIR/ca.crt" \
  -days 3650 \
  -subj "/CN=aic-pg-local-ca"

openssl req -new -newkey rsa:2048 -nodes \
  -keyout "$CERT_DIR/server.key" \
  -out "$CERT_DIR/server.csr" \
  -config "$CERT_DIR/server-openssl.cnf"

openssl x509 -req \
  -in "$CERT_DIR/server.csr" \
  -CA "$CERT_DIR/ca.crt" \
  -CAkey "$CERT_DIR/ca.key" \
  -CAcreateserial \
  -out "$CERT_DIR/server.crt" \
  -days 3650 \
  -sha256 \
  -extensions v3_req \
  -extfile "$CERT_DIR/server-openssl.cnf"

chmod 600 "$CERT_DIR/ca.key" "$CERT_DIR/server.key"
chmod 644 "$CERT_DIR/ca.crt" "$CERT_DIR/server.crt" "$CERT_DIR/server-openssl.cnf"

rm -f "$CERT_DIR/server.csr" "$CERT_DIR/ca.srl"

echo "Generated TLS CA/server certificates in $CERT_DIR"
