#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C.UTF-8 2>/dev/null || true

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo -e "\e[1;91mERRO: EXECUTE COMO ROOT (SUDO ./MENU.SH)\e[0m" >&2
  exit 1
fi

# ==============================================================================
# PALETA DE CORES ANSI (NEGRITO BRILHANTE)
# ==============================================================================
C="\e[1;96m"   # AZUL CIANO BRILHANTE NEGRITO (TEXTO PRINCIPAL E BORDAS)
Y="\e[1;93m"   # AMARELO BRILHANTE NEGRITO (COLCHETES E DESTAQUES)
W="\e[1;97m"   # BRANCO BRILHANTE NEGRITO (NÚMEROS E VALORES)
G="\e[1;92m"   # VERDE BRILHANTE NEGRITO (STATUS ONLINE / SUCESSO)
R="\e[1;91m"   # VERMELHO BRILHANTE NEGRITO (STATUS PARADO / ERRO)
NC="\e[0m"

# ==============================================================================
# CAMINHOS DO PROJETO DTUNNEL-MOD
# ==============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="/opt/dtunnel-repo"
APP_DIR="/opt/dtunnel-server"
ENV_FILE="/etc/dtunnel-server.env"
BUILD_ENV_FILE="/etc/dtunnel-apk-build.env"
CERTS_DIR="${APP_DIR}/certs"
KEYS_DIR="/root/secure"
NGINX_SITE="/etc/nginx/sites-available/dtunnel-panel"
LOG_FILE="/var/log/dtunnel-server.log"

# REGISTRA ATALHO GLOBAL 'dtunnel' NO SISTEMA
if [[ -f "${SCRIPT_DIR}/menu.sh" && "${SCRIPT_DIR}" != "/usr/local/bin" ]]; then
  mkdir -p "${REPO_DIR}"
  if [[ "${SCRIPT_DIR}" != "${REPO_DIR}" ]]; then
    cp -rf "${SCRIPT_DIR}/." "${REPO_DIR}/"
  fi
  chmod +x "${REPO_DIR}/menu.sh"
  ln -sf "${REPO_DIR}/menu.sh" /usr/local/bin/dtunnel
fi

# ==============================================================================
# FUNÇÕES DE INTERFACE E UTILITÁRIOS
# ==============================================================================
BOX_WIDTH=60

box_top() {
  local line
  line=$(printf '═%.0s' $(seq 1 ${BOX_WIDTH}))
  echo -e "${C}╔${line}╗${NC}"
}

box_sep() {
  local line
  line=$(printf '═%.0s' $(seq 1 ${BOX_WIDTH}))
  echo -e "${C}╠${line}╣${NC}"
}

box_subsep() {
  local line
  line=$(printf '─%.0s' $(seq 1 ${BOX_WIDTH}))
  echo -e "${C}╟${line}╢${NC}"
}

box_bottom() {
  local line
  line=$(printf '═%.0s' $(seq 1 ${BOX_WIDTH}))
  echo -e "${C}╚${line}╝${NC}"
}

box_center() {
  local text="$1"
  local plain
  plain=$(echo -e "${text}" | sed -E 's/\x1B\[[0-9;]*[mK]//g')
  local len=${#plain}
  local total_pad=$((BOX_WIDTH - len))
  (( total_pad < 0 )) && total_pad=0
  local left_pad=$((total_pad / 2))
  local right_pad=$((total_pad - left_pad))
  printf "${C}║%*s%b%*s║${NC}\n" "${left_pad}" "" "${text}" "${right_pad}" ""
}

box_line() {
  local text="$1"
  local plain
  plain=$(echo -e "${text}" | sed -E 's/\x1B\[[0-9;]*[mK]//g')
  local inner=$((BOX_WIDTH - 2))
  local pad=$((inner - ${#plain}))
  (( pad < 0 )) && pad=0
  printf "${C}║ %b%*s ║${NC}\n" "${text}" "${pad}" ""
}

box_opt() {
  local num="$1"
  local label="$2"
  box_line "${Y}[${W}${num}${Y}] ${C}${label}"
}

pause() {
  echo ""
  read -rp "$(echo -e "${Y}[${W}ENTER${Y}] ${C}PRESSIONE ENTER PARA VOLTAR AO MENU...${NC}")" _
}

load_env() {
  DT_PUBLIC_HOST="NÃO CONFIGURADO"
  DT_GRPC_PORT="8443"
  DT_PANEL_PORT="8080"
  DT_TLS="1"
  DT_PANEL_USER="admin"
  DT_PANEL_PASS="***"
  if [[ -f "${ENV_FILE}" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "${ENV_FILE}"
    set +a
  fi
}

set_env_var() {
  local key="$1"
  local val="$2"
  touch "${ENV_FILE}"
  chmod 600 "${ENV_FILE}"
  if grep -qE "^${key}=" "${ENV_FILE}"; then
    sed -i "s|^${key}=.*|${key}=${val}|" "${ENV_FILE}"
  else
    echo "${key}=${val}" >> "${ENV_FILE}"
  fi
}

get_status_label() {
  if systemctl is-active --quiet dtunnel-server 2>/dev/null; then
    echo -e "${G}ONLINE${NC}"
  elif [[ -d "${APP_DIR}" ]]; then
    echo -e "${R}PARADO${NC}"
  else
    echo -e "${Y}NÃO INSTALADO${NC}"
  fi
}

get_nginx_label() {
  if [[ -f "${NGINX_SITE}" ]] && systemctl is-active --quiet nginx 2>/dev/null; then
    echo -e "${G}ATIVO${NC}"
  else
    echo -e "${Y}INATIVO${NC}"
  fi
}

get_ram_usage() {
  free -m | awk '/^Mem:/ {printf "%sMB / %sMB", $3, $2}'
}

# ==============================================================================
# AÇÕES DO GERENCIADOR
# ==============================================================================
install_panel() {
  clear
  box_top
  box_center "${C}INSTALAR / REINSTALAR PAINEL DTUNNEL-MOD"
  box_bottom
  echo ""

  local default_ip
  default_ip="$(curl -4 -fsS --max-time 4 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"

  read -rp "$(echo -e "${C}IP OU DOMÍNIO PÚBLICO ${Y}[${W}${default_ip}${Y}]${C}: ${W}")" host
  echo -en "${NC}"
  host="${host:-$default_ip}"

  read -rp "$(echo -e "${C}PORTA DO SERVIDOR GRPC ${Y}[${W}8443${Y}]${C}: ${W}")" grpc_port
  echo -en "${NC}"
  grpc_port="${grpc_port:-8443}"

  read -rp "$(echo -e "${C}PORTA DO PAINEL WEB ${Y}[${W}8080${Y}]${C}: ${W}")" panel_port
  echo -en "${NC}"
  panel_port="${panel_port:-8080}"

  read -rp "$(echo -e "${C}INSTALAR AMBIENTE DE BUILD APK NA VPS? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" with_apk
  echo -en "${NC}"

  local repo_base="${SCRIPT_DIR}"
  [[ -d "${REPO_DIR}/dtunnel-server" ]] && repo_base="${REPO_DIR}"

  if [[ ! -f "${repo_base}/dtunnel-server/install.sh" ]]; then
    echo -e "${R}ERRO: ARQUIVOS DO INSTALADOR NÃO ENCONTRADOS EM ${W}${repo_base}${R}.${NC}"
    pause
    return
  fi

  echo ""
  if [[ "${with_apk,,}" == "s" && -f "${repo_base}/install-all.sh" ]]; then
    chmod +x "${repo_base}/install-all.sh"
    "${repo_base}/install-all.sh" "${host}" "${grpc_port}" "${panel_port}"
  else
    chmod +x "${repo_base}/dtunnel-server/install.sh"
    "${repo_base}/dtunnel-server/install.sh" "${host}" "${grpc_port}" "${panel_port}"
  fi

  if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow "${grpc_port}/tcp" >/dev/null 2>&1 || true
    ufw allow "${panel_port}/tcp" >/dev/null 2>&1 || true
  fi

  echo -e "${G}INSTALAÇÃO CONCLUÍDA COM SUCESSO!${NC}"
  pause
}

service_action() {
  local action="$1"
  local label="$2"
  if [[ ! -f /etc/systemd/system/dtunnel-server.service ]]; then
    echo -e "${R}O SERVIÇO DTUNNEL-SERVER AINDA NÃO ESTÁ INSTALADO.${NC}"
    pause
    return
  fi
  echo -e "${C}==> ${label} SERVIÇO DTUNNEL-SERVER...${NC}"
  systemctl "${action}" dtunnel-server
  sleep 1
  echo -e "${C}STATUS ATUAL: $(get_status_label)"
  pause
}

configure_domain() {
  clear
  load_env
  box_top
  box_center "${C}CONFIGURAR DOMÍNIO / SUBDOMÍNIO (CLOUDFLARE)"
  box_bottom
  echo ""
  echo -e "${C}HOST ATUAL : ${W}${DT_PUBLIC_HOST}${NC}"
  echo -e "${C}PORTA GRPC : ${W}${DT_GRPC_PORT}${NC}"
  echo -e "${C}PORTA WEB  : ${W}${DT_PANEL_PORT}${NC}"
  echo ""
  echo -e "${Y}ORIENTAÇÃO CLOUDFLARE:${NC}"
  echo -e "${C} • APONTE O REGISTRO ${W}A${C} DO DOMÍNIO/SUBDOMÍNIO PARA O IP DESTA VPS.${NC}"
  echo -e "${C} • PARA GRPC NA PORTA ${W}8443${C}, DEIXE A NUVEM ${W}CINZA (DNS ONLY)${C}${NC}"
  echo -e "${C}   OU UTILIZE PORTAS COMPATÍVEIS COM PROXY LARANJA (${W}2053, 2083, 2087, 2096, 8443${C}).${NC}"
  echo ""

  read -rp "$(echo -e "${C}DOMÍNIO OU SUBDOMÍNIO ${Y}(${W}EX: PAINEL.SEUDOMINIO.COM${Y})${C}: ${W}")" domain
  echo -en "${NC}"
  domain="$(echo "${domain}" | tr -d '[:space:]' | sed -E 's|^https?://||;s|/.*$||')"

  if [[ -z "${domain}" || ! "${domain}" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
    echo -e "${R}DOMÍNIO INVÁLIDO.${NC}"
    pause
    return
  fi

  set_env_var "DT_PUBLIC_HOST" "${domain}"

  if [[ -f "${CERTS_DIR}/ca.pem" && -f "${KEYS_DIR}/ca.key" && -f "${KEYS_DIR}/server.key" ]]; then
    echo -e "${C}==> REGENERANDO CERTIFICADO TLS GRPC PARA ${W}${domain}${C}...${NC}"
    openssl req -new -key "${KEYS_DIR}/server.key" -subj "/CN=${domain}" -out /tmp/dt_server.csr 2>/dev/null
    printf "subjectAltName=DNS:%s\nextendedKeyUsage=serverAuth\n" "${domain}" > /tmp/dt_ext.cnf
    openssl x509 -req -in /tmp/dt_server.csr -CA "${CERTS_DIR}/ca.pem" -CAkey "${KEYS_DIR}/ca.key" \
      -CAcreateserial -out "${CERTS_DIR}/server.pem" -days 3650 -sha256 -extfile /tmp/dt_ext.cnf 2>/dev/null
    rm -f /tmp/dt_server.csr /tmp/dt_ext.cnf
  fi

  read -rp "$(echo -e "${C}ATIVAR PROXY REVERSO NGINX ${Y}(${W}PORTAS 80/443${Y})${C} PARA O PAINEL? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" setup_nginx
  echo -en "${NC}"

  if [[ "${setup_nginx,,}" == "s" ]]; then
    export DEBIAN_FRONTEND=noninteractive
    echo -e "${C}==> INSTALANDO E CONFIGURANDO NGINX...${NC}"
    apt-get update -qq
    apt-get install -y -qq nginx certbot python3-certbot-nginx

    cat > "${NGINX_SITE}" <<EOF
server {
    listen 80;
    server_name ${domain};

    client_max_body_size 25M;

    location / {
        proxy_pass http://127.0.0.1:${DT_PANEL_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF
    ln -sf "${NGINX_SITE}" /etc/nginx/sites-enabled/dtunnel-panel
    rm -f /etc/nginx/sites-enabled/default
    nginx -t && systemctl reload nginx

    if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
      ufw allow 'Nginx Full' >/dev/null 2>&1 || true
    fi

    read -rp "$(echo -e "${C}EMITIR CERTIFICADO SSL LET'S ENCRYPT AGORA? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" issue_ssl
    echo -en "${NC}"
    if [[ "${issue_ssl,,}" == "s" ]]; then
      certbot --nginx -d "${domain}" --non-interactive --agree-tos --register-unsafely-without-email --redirect || \
        echo -e "${Y}AVISO: FALHA NO CERTBOT (VERIFIQUE A PROPAGAÇÃO DNS OU DESATIVE TEMPORARIAMENTE O PROXY CLOUDFLARE).${NC}"
    fi
  fi

  systemctl restart dtunnel-server 2>/dev/null || true
  echo ""
  echo -e "${G}DOMÍNIO ${W}${domain}${G} CONFIGURADO COM SUCESSO!${NC}"
  echo -e "${C}PAINEL DIRETO : ${W}http://${domain}:${DT_PANEL_PORT}${NC}"
  [[ "${setup_nginx,,}" == "s" ]] && echo -e "${C}PAINEL NGINX  : ${W}https://${domain}${NC}"
  echo -e "${Y}LEMBRETE: GERE UM NOVO APK PARA EMBUTIR O NOVO HOST (${W}${domain}${Y}).${NC}"
  pause
}

change_panel_port() {
  clear
  load_env
  box_top
  box_center "${C}ALTERAR PORTA PADRÃO DO PAINEL WEB"
  box_bottom
  echo ""
  echo -e "${C}PORTA ATUAL DO PAINEL : ${W}${DT_PANEL_PORT}${NC}"
  echo -e "${C}PORTA ATUAL DO GRPC   : ${W}${DT_GRPC_PORT}${NC}"
  echo ""

  read -rp "$(echo -e "${C}NOVA PORTA PARA O PAINEL WEB ${Y}(${W}1-65535${Y})${C}: ${W}")" new_port
  echo -en "${NC}"

  if [[ ! "${new_port}" =~ ^[0-9]+$ ]] || (( new_port < 1 || new_port > 65535 )); then
    echo -e "${R}PORTA INVÁLIDA.${NC}"
    pause
    return
  fi

  if [[ "${new_port}" == "${DT_GRPC_PORT}" ]]; then
    echo -e "${R}A PORTA DO PAINEL NÃO PODE SER IGUAL À PORTA GRPC (${W}${DT_GRPC_PORT}${R}).${NC}"
    pause
    return
  fi

  if ss -tuln | grep -qE ":${new_port}\b" && [[ "${new_port}" != "${DT_PANEL_PORT}" ]]; then
    echo -e "${R}A PORTA ${W}${new_port}${R} JÁ ESTÁ EM USO POR OUTRO SERVIÇO.${NC}"
    pause
    return
  fi

  set_env_var "DT_PANEL_PORT" "${new_port}"

  if [[ -f "${NGINX_SITE}" ]]; then
    sed -i "s|proxy_pass http://127.0.0.1:[0-9]\+;|proxy_pass http://127.0.0.1:${new_port};|g" "${NGINX_SITE}"
    nginx -t >/dev/null 2>&1 && systemctl reload nginx || true
  fi

  if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow "${new_port}/tcp" >/dev/null 2>&1 || true
  fi

  systemctl restart dtunnel-server 2>/dev/null || true
  echo -e "${G}PORTA DO PAINEL ALTERADA PARA ${W}${new_port}${G} COM SUCESSO!${NC}"
  echo -e "${C}NOVO ACESSO: ${W}http://${DT_PUBLIC_HOST}:${new_port}${NC}"
  pause
}

change_grpc_port() {
  clear
  load_env
  box_top
  box_center "${C}ALTERAR PORTA DO SERVIDOR GRPC"
  box_bottom
  echo ""
  echo -e "${C}PORTA ATUAL DO GRPC   : ${W}${DT_GRPC_PORT}${NC}"
  echo -e "${C}PORTA ATUAL DO PAINEL : ${W}${DT_PANEL_PORT}${NC}"
  echo ""

  read -rp "$(echo -e "${C}NOVA PORTA PARA O SERVIDOR GRPC ${Y}(${W}1-65535${Y})${C}: ${W}")" new_grpc
  echo -en "${NC}"

  if [[ ! "${new_grpc}" =~ ^[0-9]+$ ]] || (( new_grpc < 1 || new_grpc > 65535 )); then
    echo -e "${R}PORTA INVÁLIDA.${NC}"
    pause
    return
  fi

  if [[ "${new_grpc}" == "${DT_PANEL_PORT}" ]]; then
    echo -e "${R}A PORTA GRPC NÃO PODE SER IGUAL À PORTA DO PAINEL (${W}${DT_PANEL_PORT}${R}).${NC}"
    pause
    return
  fi

  if ss -tuln | grep -qE ":${new_grpc}\b" && [[ "${new_grpc}" != "${DT_GRPC_PORT}" ]]; then
    echo -e "${R}A PORTA ${W}${new_grpc}${R} JÁ ESTÁ EM USO POR OUTRO SERVIÇO.${NC}"
    pause
    return
  fi

  set_env_var "DT_GRPC_PORT" "${new_grpc}"

  if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow "${new_grpc}/tcp" >/dev/null 2>&1 || true
  fi

  systemctl restart dtunnel-server 2>/dev/null || true
  echo -e "${G}PORTA GRPC ALTERADA PARA ${W}${new_grpc}${G} COM SUCESSO!${NC}"
  echo -e "${Y}LEMBRETE: GERE UM NOVO APK APONTANDO PARA A PORTA ${W}${new_grpc}${Y}.${NC}"
  pause
}

show_credentials() {
  clear
  load_env
  box_top
  box_center "${C}CREDENCIAIS E ENDPOINTS DO SISTEMA"
  box_sep
  box_line "${C}STATUS   : $(get_status_label)"
  box_line "${C}NGINX    : $(get_nginx_label)"
  box_line "${C}HOST     : ${W}${DT_PUBLIC_HOST}"
  box_line "${C}PAINEL   : ${W}http://${DT_PUBLIC_HOST}:${DT_PANEL_PORT}"
  box_line "${C}GRPC     : ${W}${DT_PUBLIC_HOST}:${DT_GRPC_PORT} ${Y}(${W}TLS=${DT_TLS}${Y})"
  box_line "${C}USUÁRIO  : ${W}${DT_PANEL_USER}"
  box_line "${C}SENHA    : ${W}${DT_PANEL_PASS}"
  box_bottom
  pause
}

uninstall_panel() {
  clear
  box_top
  box_center "${R}DESINSTALAR PAINEL E SERVIDOR DTUNNEL-MOD"
  box_bottom
  echo ""

  read -rp "$(echo -e "${Y}CONFIRMA A DESINSTALAÇÃO DO DTUNNEL-SERVER? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" confirm
  echo -en "${NC}"
  if [[ "${confirm,,}" != "s" ]]; then
    return
  fi

  read -rp "$(echo -e "${C}APAGAR TAMBÉM BANCO JSON, TEMAS E CERTIFICADOS? ${Y}(${W}S${Y}/${W}N${Y})${C}: ${W}")" wipe_data
  echo -en "${NC}"

  systemctl stop dtunnel-server 2>/dev/null || true
  systemctl disable dtunnel-server 2>/dev/null || true
  rm -f /etc/systemd/system/dtunnel-server.service
  systemctl daemon-reload

  rm -f "${NGINX_SITE}" /etc/nginx/sites-enabled/dtunnel-panel
  systemctl reload nginx 2>/dev/null || true

  if [[ "${wipe_data,,}" == "s" ]]; then
    rm -rf "${APP_DIR}"
    rm -f "${ENV_FILE}" "${LOG_FILE}"
    echo -e "${G}PAINEL E DADOS REMOVIDOS. CHAVES EM /root/secure E CONFIGURAÇÃO DE ASSINATURA PRESERVADAS.${NC}"
  else
    rm -rf "${APP_DIR}/src" "${APP_DIR}/public" "${APP_DIR}/protos" "${APP_DIR}/node_modules" "${APP_DIR}/package.json"
    echo -e "${G}SERVIÇO REMOVIDO. DADOS EM ${W}${APP_DIR}/data${G} E CHAVES EM ${W}${KEYS_DIR}${G} MANTIDOS.${NC}"
  fi

  rm -f /usr/local/bin/dtunnel
  rm -rf "${REPO_DIR}"
  pause
}

# ==============================================================================
# LOOP PRINCIPAL DO MENU
# ==============================================================================
while true; do
  load_env
  clear
  box_top
  box_center "${C}DTUNNEL-MOD • GERENCIADOR OFICIAL DE SERVIDOR"
  box_sep
  box_line "${C}STATUS : $(get_status_label)   ${C}│ NGINX : $(get_nginx_label)   ${C}│ RAM: ${W}$(get_ram_usage)"
  box_line "${C}HOST   : ${W}${DT_PUBLIC_HOST}"
  box_line "${C}PAINEL : ${W}:${DT_PANEL_PORT}        ${C}│ GRPC  : ${W}:${DT_GRPC_PORT} ${Y}(${W}TLS=${DT_TLS}${Y})"
  box_sep
  box_opt "01" "INSTALAR / REINSTALAR PAINEL E SERVIDOR"
  box_opt "02" "INICIAR SERVIÇO DO PAINEL"
  box_opt "03" "PARAR SERVIÇO DO PAINEL"
  box_opt "04" "REINICIAR SERVIÇO DO PAINEL"
  box_subsep
  box_opt "05" "ADICIONAR DOMÍNIO / SUBDOMÍNIO (CLOUDFLARE)"
  box_opt "06" "MUDAR PORTA PADRÃO DO PAINEL WEB"
  box_opt "07" "MUDAR PORTA DO SERVIDOR GRPC"
  box_subsep
  box_opt "08" "VER CREDENCIAIS E ENDPOINTS DE ACESSO"
  box_opt "09" "MONITORAR LOGS EM TEMPO REAL (CTRL+C SAI)"
  box_opt "10" "DESINSTALAR PAINEL COMPLETAMENTE"
  box_subsep
  box_opt "00" "SAIR DO GERENCIADOR"
  box_bottom
  echo ""
  read -rp "$(echo -e "${Y}[${W}►${Y}] ${C}DIGITE A OPÇÃO DESEJADA: ${W}")" opt
  echo -en "${NC}"

  case "${opt}" in
    1|01) install_panel ;;
    2|02) service_action "start" "INICIANDO" ;;
    3|03) service_action "stop" "PARANDO" ;;
    4|04) service_action "restart" "REINICIANDO" ;;
    5|05) configure_domain ;;
    6|06) change_panel_port ;;
    7|07) change_grpc_port ;;
    8|08) show_credentials ;;
    9|09) clear; tail -n 50 -f "${LOG_FILE}" || true ;;
    10)   uninstall_panel ;;
    0|00) clear; exit 0 ;;
    *)    echo -e "${R}OPÇÃO INVÁLIDA! TENTE NOVAMENTE.${NC}"; sleep 1 ;;
  esac
done
