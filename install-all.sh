#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Erro: execute como root (sudo ./install-all.sh)" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PUBLIC_HOST="${1:-}"
GRPC_PORT="${2:-8443}"
PANEL_PORT="${3:-8080}"

echo "==> [1/3] Instalando dependências de build Android (JDK, apktool, apksigner, zipalign)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq openjdk-17-jdk-headless apktool apksigner zipalign python3 unzip

echo "==> [2/3] Preparando diretório do compilador APK em /root/apk-build/dtunnel-mod..."
mkdir -p /root/apk-build/dtunnel-mod /root/secure
chmod 700 /root/secure
cp -r "${SCRIPT_DIR}/dtunnel-mod/." /root/apk-build/dtunnel-mod/
chmod +x /root/apk-build/dtunnel-mod/make_mod.sh \
         /root/apk-build/dtunnel-mod/sync_keys.sh \
         /root/apk-build/dtunnel-mod/patch/patch_apk.py

echo "==> [3/3] Instalando e iniciando o DTunnel Server..."
chmod +x "${SCRIPT_DIR}/dtunnel-server/install.sh"
"${SCRIPT_DIR}/dtunnel-server/install.sh" "${PUBLIC_HOST}" "${GRPC_PORT}" "${PANEL_PORT}"

echo ""
echo "======================================================"
echo " Instalação completa finalizada!"
echo " Próximo passo para gerar APK pelo painel:"
echo " 1. Envie o APK base para /root/apk-build/dtunnel-mod/apk/DTunnel_5.0.0.apk"
echo " 2. Ajuste /etc/dtunnel-apk-build.env se necessário"
echo "======================================================"
