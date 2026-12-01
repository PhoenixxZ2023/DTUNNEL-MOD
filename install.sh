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
# Versão a instalar: branch, tag ou hash de commit. Para máxima segurança, fixe um commit
# que você revisou:  DTUNNEL_REF=<hash> bash dtunnel-install.sh
REPO_REF="${DTUNNEL_REF:-main}"

echo -e "${C}==> PREPARANDO AMBIENTE DTUNNEL-MOD...${NC}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git curl ca-certificates

echo -e "${C}==> BAIXANDO ${W}${REPO_REF}${C} DE ${W}${REPO_URL}${C}...${NC}"
if [[ ! -d "${REPO_DIR}/.git" ]]; then
  rm -rf "${REPO_DIR}"
  git init -q "${REPO_DIR}"
  git -C "${REPO_DIR}" remote add origin "${REPO_URL}"
fi
git -C "${REPO_DIR}" remote set-url origin "${REPO_URL}"
git -C "${REPO_DIR}" fetch -q origin "${REPO_REF}"

# Mostra exatamente o que será executado como root e pede confirmação.
echo -e "${C}COMMIT A INSTALAR:${NC}"
git -C "${REPO_DIR}" log -1 --format='  %H%n  AUTOR : %an <%ae>%n  DATA  : %ad%n  TÍTULO: %s' FETCH_HEAD
if [[ "${DTUNNEL_ASSUME_YES:-0}" != "1" ]]; then
  if [[ ! -r /dev/tty ]]; then
    echo -e "${R}SEM TERMINAL PARA CONFIRMAR. REEXECUTE COM DTUNNEL_ASSUME_YES=1 SE CONFIA NESTE COMMIT.${NC}" >&2
    exit 1
  fi
  read -rp "$(echo -e "${Y}INSTALAR ESTE COMMIT COMO ROOT? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" confirm </dev/tty
  echo -en "${NC}"
  if [[ "${confirm,,}" != "s" ]]; then
    echo -e "${R}INSTALAÇÃO CANCELADA.${NC}"
    exit 1
  fi
fi
git -C "${REPO_DIR}" checkout -q -f --detach FETCH_HEAD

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
