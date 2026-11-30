#!/usr/bin/env bash
set -euo pipefail

C="\e[1;96m"
Y="\e[1;93m"
W="\e[1;97m"
G="\e[1;92m"
R="\e[1;91m"
NC="\e[0m"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo -e "${R}ERRO: EXECUTE COMO ROOT (SUDO BASH INSTALL.SH)${NC}" >&2
  exit 1
fi

# Prefira a distribuição local quando executado a partir do ZIP extraído.
local_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${local_dir}/menu.sh" && -f "${local_dir}/dtunnel-server/install.sh" ]]; then
  exec bash "${local_dir}/menu.sh"
fi

REPO_URL="https://github.com/PhoenixxZ2023/DTUNNEL-Mod.git"
REPO_DIR="/opt/dtunnel-repo"

echo -e "${C}==> PREPARANDO AMBIENTE DTUNNEL-MOD...${NC}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git curl ca-certificates

if [[ -d "${REPO_DIR}/.git" ]]; then
  echo -e "${C}==> ATUALIZANDO REPOSITÓRIO EM ${W}${REPO_DIR}${C}...${NC}"
  git -C "${REPO_DIR}" fetch --all -q
  git -C "${REPO_DIR}" reset --hard origin/main -q
else
  rm -rf "${REPO_DIR}"
  echo -e "${C}==> CLONANDO REPOSITÓRIO ${W}${REPO_URL}${C}...${NC}"
  git clone -q "${REPO_URL}" "${REPO_DIR}"
fi

chmod +x "${REPO_DIR}/menu.sh"
[[ -f "${REPO_DIR}/install-all.sh" ]] && chmod +x "${REPO_DIR}/install-all.sh"
[[ -f "${REPO_DIR}/dtunnel-server/install.sh" ]] && chmod +x "${REPO_DIR}/dtunnel-server/install.sh"
chmod +x "${REPO_DIR}/dtunnel-mod/"*.sh "${REPO_DIR}/dtunnel-mod/patch/patch_apk.py" 2>/dev/null || true

ln -sf "${REPO_DIR}/menu.sh" /usr/local/bin/dtunnel

echo -e "${G}GERENCIADOR INSTALADO! COMANDO GLOBAL: ${Y}[${W}dtunnel${Y}]${NC}"
sleep 1

if [[ -t 0 ]]; then
  exec /usr/local/bin/dtunnel
else
  exec /usr/local/bin/dtunnel </dev/tty
fi
