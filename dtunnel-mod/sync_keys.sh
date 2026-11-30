#!/usr/bin/env bash
set -euo pipefail

HOST="${1:-}"
SSH_USER="${2:-root}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CERTS_DIR="${SCRIPT_DIR}/certs"

if [[ -z "${HOST}" ]]; then
  echo "Uso: $0 <IP_OU_DOMINIO_VPS> [usuario_ssh]" >&2
  exit 1
fi

mkdir -p "${CERTS_DIR}"
echo "==> Sincronizando chaves públicas de ${SSH_USER}@${HOST}..."
scp -o StrictHostKeyChecking=accept-new \
  "${SSH_USER}@${HOST}:/opt/dtunnel-server/certs/ca.pem" \
  "${SSH_USER}@${HOST}:/opt/dtunnel-server/certs/server_reply_key.json" \
  "${CERTS_DIR}/"

echo "==> Chaves sincronizadas com sucesso em ${CERTS_DIR}"
