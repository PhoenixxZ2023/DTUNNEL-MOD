#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Erro: execute como root (sudo ./install-all.sh)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVICE_USER="dtunnel"
BUILD_DIR="/var/lib/dtunnel/apk-build/dtunnel-mod"
PUBLIC_HOST="${1:-}"
GRPC_PORT="${2:-8443}"
PANEL_PORT="${3:-8080}"

echo "==> [1/3] Instalando dependências de build Android (JDK, apktool, apksigner, zipalign)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq openjdk-17-jdk-headless apktool apksigner zipalign python3 unzip

# O servidor é instalado primeiro: ele cria o usuário '${SERVICE_USER}' e migra
# instalações antigas (/root/apk-build -> /var/lib/dtunnel/apk-build).
echo "==> [2/3] Instalando e iniciando o DTunnel Server..."
chmod +x "${SCRIPT_DIR}/dtunnel-server/install.sh"
"${SCRIPT_DIR}/dtunnel-server/install.sh" "${PUBLIC_HOST}" "${GRPC_PORT}" "${PANEL_PORT}"

echo "==> [3/3] Preparando diretório do compilador APK em ${BUILD_DIR}..."
mkdir -p "${BUILD_DIR}"
cp -r "${SCRIPT_DIR}/dtunnel-mod/." "${BUILD_DIR}/"
chmod +x "${BUILD_DIR}/make_mod.sh" \
         "${BUILD_DIR}/sync_keys.sh" \
         "${BUILD_DIR}/patch/patch_apk.py"
chown -R "${SERVICE_USER}:${SERVICE_USER}" /var/lib/dtunnel/apk-build

echo ""
echo "======================================================"
echo " Instalação completa finalizada!"
echo " Próximo passo para gerar APK pelo painel:"
echo " 1. Envie o APK base para ${BUILD_DIR}/apk/DTunnel_5.0.0.apk"
echo "    (e: chown ${SERVICE_USER}:${SERVICE_USER} nesse arquivo)"
echo " 2. Defina DT_APK_SIGNING_KEY_PASS em /etc/dtunnel-apk-build.env"
echo "    e reinicie: systemctl restart dtunnel-server"
echo "======================================================"
