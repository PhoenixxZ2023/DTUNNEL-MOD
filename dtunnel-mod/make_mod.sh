#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Quando chamado pelo painel (usuário "dtunnel"), as variáveis DT_APK_* já vêm no ambiente.
# O arquivo só é lido se o usuário atual tiver permissão (root ou grupo dtunnel).
if [[ -r /etc/dtunnel-apk-build.env ]]; then
  set -a
  # shellcheck disable=SC1091
  source /etc/dtunnel-apk-build.env
  set +a
fi

HOST="${1:-${DT_PUBLIC_HOST:-}}"
PORT="${2:-${DT_GRPC_PORT:-8443}}"
ORIG_APK="${DT_APK_ORIG:-${SCRIPT_DIR}/apk/DTunnel_5.0.0.apk}"
CERTS_DIR="${SCRIPT_DIR}/certs"
WORK_DIR="${SCRIPT_DIR}/work"
DIST_DIR="${SCRIPT_DIR}/dist"
OUT_ALIGNED="${WORK_DIR}/dt_patched_aligned.apk"
OUT_SIGNED="${DIST_DIR}/dt_patched_signed.apk"

KEYSTORE="${DT_APK_SIGNING_KEY:-/var/lib/dtunnel/secure/dtunnel-signing.jks}"
KEY_ALIAS="${DT_APK_SIGNING_KEY_ALIAS:-dt}"
KEY_PASS="${DT_APK_SIGNING_KEY_PASS:-}"
# A senha é repassada às ferramentas por variável de ambiente (env:), nunca na linha de
# comando, para não aparecer em `ps` / /proc/<pid>/cmdline.
export DT_APK_SIGNING_KEY_PASS="${KEY_PASS}"

if [[ -z "${HOST}" ]]; then
  echo "Uso: $0 <IP_OU_DOMINIO> [PORTA_GRPC]" >&2
  exit 1
fi

if [[ ! -f "${ORIG_APK}" ]]; then
  echo "Erro: APK original não encontrado em ${ORIG_APK}" >&2
  exit 1
fi

if [[ ! -f "${CERTS_DIR}/ca.pem" || ! -f "${CERTS_DIR}/server_reply_key.json" ]]; then
  echo "Erro: ca.pem ou server_reply_key.json ausente em ${CERTS_DIR}" >&2
  exit 1
fi

for tool in apktool zipalign apksigner python3 keytool; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "Erro: ferramenta obrigatória não encontrada no PATH: ${tool}" >&2
    exit 1
  fi
done

if [[ ! -f "${KEYSTORE}" ]]; then
  echo "==> Gerando keystore de assinatura em ${KEYSTORE}..."
  mkdir -p "$(dirname "${KEYSTORE}")"
  if [[ -z "${KEY_PASS}" ]]; then
    echo "Configure DT_APK_SIGNING_KEY_PASS antes de criar a keystore." >&2
    exit 1
  fi
  keytool -genkeypair -v -keystore "${KEYSTORE}" -alias "${KEY_ALIAS}" \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass:env DT_APK_SIGNING_KEY_PASS -keypass:env DT_APK_SIGNING_KEY_PASS \
    -dname "CN=DTunnel Mod, OU=Mobile, O=DTunnel, L=BR, ST=SP, C=BR"
  chmod 600 "${KEYSTORE}"
elif [[ -z "${KEY_PASS}" ]]; then
  # Não existe mais senha padrão embutida no script. Keystores criadas por versões antigas
  # usavam "dtunnel2026": informe-a (ou troque-a com keytool -storepasswd) em DT_APK_SIGNING_KEY_PASS.
  echo "Erro: defina DT_APK_SIGNING_KEY_PASS em /etc/dtunnel-apk-build.env para usar a keystore ${KEYSTORE}." >&2
  exit 1
fi

rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}" "${DIST_DIR}"

echo "==> Descompilando APK base..."
apktool d -f "${ORIG_APK}" -o "${WORK_DIR}/decompiled"

echo "==> Aplicando patches de endpoint (${HOST}:${PORT}), CA e chave pública..."
python3 "${SCRIPT_DIR}/patch/patch_apk.py" \
  --decompiled "${WORK_DIR}/decompiled" \
  --host "${HOST}" \
  --port "${PORT}" \
  --ca "${CERTS_DIR}/ca.pem" \
  --reply-key "${CERTS_DIR}/server_reply_key.json"

echo "==> Recompilando APK..."
apktool_version="$(apktool --version)"
resource_args=()
if [[ "$apktool_version" =~ ^2\.[0-8]\. ]]; then
  resource_args+=(--use-aapt2)
  if aapt2_path="$(command -v aapt2)"; then
    resource_args+=(-a "$aapt2_path")
  fi
fi
echo "==> Empacotando recursos com AAPT2 (Apktool ${apktool_version})..."
apktool b "${resource_args[@]}" "${WORK_DIR}/decompiled" -o "${WORK_DIR}/dt_unaligned.apk"

echo "==> Alinhando e assinando APK..."
zipalign -f -p 4 "${WORK_DIR}/dt_unaligned.apk" "${OUT_ALIGNED}"
apksigner sign \
  --ks "${KEYSTORE}" \
  --ks-key-alias "${KEY_ALIAS}" \
  --ks-pass env:DT_APK_SIGNING_KEY_PASS \
  --key-pass env:DT_APK_SIGNING_KEY_PASS \
  --out "${OUT_SIGNED}" \
  "${OUT_ALIGNED}"

apksigner verify --verbose "${OUT_SIGNED}"
echo "==> APK pronto: ${OUT_SIGNED}"
