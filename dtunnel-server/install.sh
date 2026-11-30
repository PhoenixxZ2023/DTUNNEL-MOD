#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Erro: execute como root (sudo ./install.sh)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="/opt/dtunnel-server"
DATA_DIR="${APP_DIR}/data"
CERTS_DIR="${APP_DIR}/certs"
KEYS_DIR="/root/secure"
ENV_FILE="/etc/dtunnel-server.env"
BUILD_ENV_FILE="/etc/dtunnel-apk-build.env"

PUBLIC_HOST="${1:-}"
GRPC_PORT="${2:-8443}"
PANEL_PORT="${3:-8080}"

if [[ -z "$PUBLIC_HOST" ]]; then
  PUBLIC_HOST="$(curl -4 -fsS --max-time 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
fi

echo "==> Instalando dependências do sistema..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl openssl ca-certificates jq

if ! command -v node >/dev/null 2>&1 || [[ "$(node -v | sed 's/v//' | cut -d. -f1)" -lt 18 ]]; then
  echo "==> Instalando Node.js 20 LTS..."
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y -qq nodejs
fi

echo "==> Copiando arquivos do servidor para ${APP_DIR}..."
mkdir -p "${APP_DIR}" "${DATA_DIR}" "${CERTS_DIR}" "${KEYS_DIR}"
chmod 700 "${KEYS_DIR}"

cp -r "${SCRIPT_DIR}/src" "${APP_DIR}/"
cp -r "${SCRIPT_DIR}/public" "${APP_DIR}/"
cp -r "${SCRIPT_DIR}/protos" "${APP_DIR}/"
cp -r "${SCRIPT_DIR}/templates" "${APP_DIR}/"
cp "${SCRIPT_DIR}/package.json" "${APP_DIR}/"

for f in configs.json categories.json cdns.json app_configs.json texts.json; do
  if [[ ! -f "${DATA_DIR}/${f}" ]]; then
    cp "${SCRIPT_DIR}/templates/data/${f}" "${DATA_DIR}/${f}"
  fi
done

echo "==> Instalando pacotes Node.js..."
cd "${APP_DIR}"
npm install --omit=dev --no-audit --no-fund

if [[ ! -f "${CERTS_DIR}/ca.pem" || ! -f "${CERTS_DIR}/server.pem" ]]; then
  echo "==> Gerando CA e certificado TLS para ${PUBLIC_HOST}..."
  openssl genrsa -out "${KEYS_DIR}/ca.key" 4096 2>/dev/null
  openssl req -x509 -new -nodes -key "${KEYS_DIR}/ca.key" -sha256 -days 3650 \
    -subj "/CN=DTunnel Root CA" -out "${CERTS_DIR}/ca.pem" 2>/dev/null

  openssl genrsa -out "${KEYS_DIR}/server.key" 2048 2>/dev/null
  openssl req -new -key "${KEYS_DIR}/server.key" -subj "/CN=${PUBLIC_HOST}" -out /tmp/dt_server.csr 2>/dev/null

  SAN_TYPE="DNS"
  if [[ "${PUBLIC_HOST}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    SAN_TYPE="IP"
  fi
  printf "subjectAltName=%s:%s\nextendedKeyUsage=serverAuth\n" "${SAN_TYPE}" "${PUBLIC_HOST}" > /tmp/dt_ext.cnf
  openssl x509 -req -in /tmp/dt_server.csr -CA "${CERTS_DIR}/ca.pem" -CAkey "${KEYS_DIR}/ca.key" \
    -CAcreateserial -out "${CERTS_DIR}/server.pem" -days 3650 -sha256 -extfile /tmp/dt_ext.cnf 2>/dev/null
  rm -f /tmp/dt_server.csr /tmp/dt_ext.cnf
  chmod 600 "${KEYS_DIR}/ca.key" "${KEYS_DIR}/server.key"
fi

if [[ ! -f "${KEYS_DIR}/server_reply_key.pem" || ! -f "${CERTS_DIR}/server_reply_key.json" ]]; then
  echo "==> Gerando par de chaves ECDSA P-256 para assinatura de respostas..."
  openssl ecparam -name prime256v1 -genkey -noout -out "${KEYS_DIR}/server_reply_key.pem" 2>/dev/null
  chmod 600 "${KEYS_DIR}/server_reply_key.pem"
  node -e '
    const fs = require("fs");
    const crypto = require("crypto");
    const pem = fs.readFileSync(process.argv[1], "utf8");
    const pub = crypto.createPublicKey(pem);
    const jwk = pub.export({ format: "jwk" });
    const spkiDer = pub.export({ format: "der", type: "spki" });
    fs.writeFileSync(process.argv[2], JSON.stringify({
      alg: "ES256",
      kty: jwk.kty,
      crv: jwk.crv,
      x: jwk.x,
      y: jwk.y,
      spki_base64: spkiDer.toString("base64")
    }, null, 2) + "\n");
  ' "${KEYS_DIR}/server_reply_key.pem" "${CERTS_DIR}/server_reply_key.json"
fi

if [[ ! -f "${ENV_FILE}" ]]; then
  DEFAULT_PASS="$(openssl rand -base64 12 | tr -dc 'A-Za-z0-9' | head -c 14)"
  cat > "${ENV_FILE}" <<EOF
DT_PUBLIC_HOST=${PUBLIC_HOST}
DT_GRPC_PORT=${GRPC_PORT}
DT_PANEL_PORT=${PANEL_PORT}
DT_TLS=1
DT_DATA_DIR=${DATA_DIR}
DT_CERTS_DIR=${CERTS_DIR}
DT_KEYS_DIR=${KEYS_DIR}
DT_PANEL_USER=admin
DT_PANEL_PASS=${DEFAULT_PASS}
EOF
  chmod 600 "${ENV_FILE}"
fi

if [[ ! -f "${BUILD_ENV_FILE}" ]]; then
  cp "${SCRIPT_DIR}/templates/dtunnel-apk-build.env.example" "${BUILD_ENV_FILE}"
  chmod 600 "${BUILD_ENV_FILE}"
fi

cat > /etc/systemd/system/dtunnel-server.service <<EOF
[Unit]
Description=DTunnel gRPC & Admin Panel Server
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${APP_DIR}
EnvironmentFile=-${ENV_FILE}
EnvironmentFile=-${BUILD_ENV_FILE}
ExecStart=/usr/bin/node ${APP_DIR}/src/server.js
Restart=always
RestartSec=3
StandardOutput=append:/var/log/dtunnel-server.log
StandardError=append:/var/log/dtunnel-server.log

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable dtunnel-server
systemctl restart dtunnel-server

source "${ENV_FILE}"
echo ""
echo "======================================================"
echo " DTunnel Server instalado com sucesso!"
echo " Painel Web : http://${DT_PUBLIC_HOST}:${DT_PANEL_PORT}"
echo " Usuário    : ${DT_PANEL_USER:-admin}"
echo " Senha      : ${DT_PANEL_PASS}"
echo " gRPC       : ${DT_PUBLIC_HOST}:${DT_GRPC_PORT} (TLS=${DT_TLS})"
echo "======================================================"
