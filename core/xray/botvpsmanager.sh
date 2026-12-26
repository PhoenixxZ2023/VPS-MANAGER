#!/bin/bash
# Gerenciador oficial do VPS-MANAGER, baseado no bot do XRAY2026.
set -Eeuo pipefail
trap 'echo -e "\n\033[1;31m[ERRO]\033[0m Falha na linha $LINENO (codigo: $?)"; read -rp "Enter...";' ERR

LOG_FILE="/var/log/vps-manager-bot-install.log"

BOT_DIR="/etc/vps-manager/core/xray"
BOT_SOURCE="${1:-$BOT_DIR/botvpsmanager.py}"
PROVISION_SOURCE="${2:-$BOT_DIR/provision}"
ACCOUNTS_SOURCE="${3:-$BOT_DIR/xray_accounts.py}"
# The manager passes its versioned menu renderer as the fourth argument.
THEME_SOURCE="${4:-${BASH_SOURCE[0]%/*}/../menu_theme.sh}"
if [[ -r $THEME_SOURCE ]]; then source "$THEME_SOURCE"; fi
BOT_SHA="bc02628474db3f3162c2af801c299497d64d3ca253720f363b823dbeb1fad356"
PROVISION_SHA="2efb86f3d53207dc9a159c799bf14278e40e84969d153b9dce7934b8a9fb631f"
ACCOUNTS_SHA="34ba2f29d64d15c7cce6bc5ffc7620ec8b91a3bec723bdc7ba2cde22c4950433"
ENV_FILE="/opt/XrayTools/.bot_env"
VENV="/opt/XrayTools/vps-manager-venv"
UNIT="/etc/systemd/system/botxray.service"

VERMELHO='\033[1;31m'
VERDE='\033[1;32m'
AMARELO='\033[1;33m'
AZUL='\033[1;34m'
RESET='\033[0m'

export DEBIAN_FRONTEND=noninteractive

_PKG_MANAGER=""
_APT_UPDATED=0
_detect_pkg_manager() {
    [ -n "$_PKG_MANAGER" ] && return
    if   command -v apt-get &>/dev/null; then _PKG_MANAGER="apt"
    elif command -v dnf     &>/dev/null; then _PKG_MANAGER="dnf"
    elif command -v yum     &>/dev/null; then _PKG_MANAGER="yum"
    elif command -v pacman  &>/dev/null; then _PKG_MANAGER="pacman"
    else echo -e "${VERMELHO}Gerenciador de pacotes nao detectado.${RESET}"; exit 1; fi
}

ensure_pkg() {
    local bin="$1" pkg="$2"
    command -v "$bin" &>/dev/null && return 0
    _detect_pkg_manager
    case "$_PKG_MANAGER" in
        apt)
            [ "$_APT_UPDATED" -eq 0 ] && { apt-get update -y >>"$LOG_FILE" 2>&1 || true; _APT_UPDATED=1; }
            apt-get install -y "$pkg" >>"$LOG_FILE" 2>&1 ;;
        dnf|yum) "$_PKG_MANAGER" install -y "$pkg" >>"$LOG_FILE" 2>&1 ;;
        pacman)  pacman -Sy --noconfirm "$pkg"      >>"$LOG_FILE" 2>&1 ;;
    esac
}

[ "${EUID:-$(id -u)}" -ne 0 ] && { echo -e "${VERMELHO}Execute como root!${RESET}"; exit 1; }

_wait_service_active() {
    local svc="$1" tries=5
    while [ "$tries" -gt 0 ]; do
        systemctl is-active --quiet "$svc" 2>/dev/null && return 0
        sleep 1
        tries=$(( tries - 1 ))
    done
    return 1
}

# ==========================================
# FUNÇÃO DE INSTALAÇÃO
# ==========================================
_publish_file() {
    local staged
    staged=$(mktemp "$BOT_DIR/.botvpsmanager.XXXXXX")
    install -m "$3" "$1" "$staged"
    mv -f "$staged" "$2"
}

func_install_bot() {
    # Verifica a revisão antes de alterar o bot existente.
    if ! printf '%s  %s\n' "$BOT_SHA" "$BOT_SOURCE" \
            "$PROVISION_SHA" "$PROVISION_SOURCE" "$ACCOUNTS_SHA" "$ACCOUNTS_SOURCE" | sha256sum --status -c -; then
        echo "Arquivo do bot ausente ou incompatível. Atualize o VPS-MANAGER."
        return 1
    fi
    if [[ -f "$UNIT" ]] && ! grep -Eq '^ExecStart=.* /etc/vps-manager/core/xray/(botxray|botvpsmanager)\.py$' "$UNIT"; then
        echo "Um bot XRAY2026 independente usa botxray.service. Não foi alterado."
        echo "Migre esse serviço separadamente antes de instalar o bot do VPS-MANAGER."
        return 1
    fi
    local legacy=0 legacy_enabled=0
    if systemctl is-active --quiet vps-bot.service || systemctl is-enabled --quiet vps-bot.service; then
        read -r -p "Substituir o bot antigo (vps-bot.service) sem apagar a configuração? [s/N] " migrar
        [[ "$migrar" =~ ^[sS]$ ]] || return 0
        legacy=1
        if systemctl is-enabled --quiet vps-bot.service; then legacy_enabled=1; fi
    fi
    : > "$LOG_FILE"
    clear
    echo -e "${AZUL}==================================================${RESET}"
    echo -e "${AMARELO}     INSTALADOR BOT OFICIAL DO VPS-MANAGER      ${RESET}"
    echo -e "${AZUL}==================================================${RESET}"
    echo ""

    echo "Preparando ambiente..."
    ensure_pkg python3    python3
    ensure_pkg curl       curl
    ensure_pkg jq         jq
    ensure_pkg sudo       sudo
    ensure_pkg tar        tar

    if ! python3 -c "import ensurepip, venv" >/dev/null 2>&1; then
        _detect_pkg_manager
        local py_ver
        py_ver=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")' 2>/dev/null || echo "")
        case "$_PKG_MANAGER" in
            apt)
                if [ "$_APT_UPDATED" -eq 0 ]; then
                    apt-get update -y >>"$LOG_FILE" 2>&1 || true
                    _APT_UPDATED=1
                fi
                apt-get install -y python3-venv ${py_ver:+"python${py_ver}-venv"} >>"$LOG_FILE" 2>&1 || true
                ;;
            dnf|yum) "$_PKG_MANAGER" install -y python3-virtualenv >>"$LOG_FILE" 2>&1 || true ;;
            pacman)  pacman -Sy --noconfirm python-virtualenv >>"$LOG_FILE" 2>&1 || true ;;
        esac
    fi

    if ! python3 -c "import ensurepip, venv" >/dev/null 2>&1; then
        echo -e "${VERMELHO}Falha ao instalar python3-venv (ensurepip indisponivel). Veja: ${LOG_FILE}${RESET}"
        sleep 2
        return 1
    fi

    mkdir -p /opt/XrayTools

    local bot_token="" admin_id="" trocar=""
    # Reaproveita apenas os campos esperados; não executa arquivos de configuração.
    if [[ -r "$ENV_FILE" ]]; then
        bot_token=$(sed -n 's/^BOT_TOKEN=//p' "$ENV_FILE")
        admin_id=$(sed -n 's/^ADMIN_ID=//p' "$ENV_FILE")
    elif [[ "$legacy" == 1 && -r /etc/vps-manager/telegram_bot/config.env ]]; then
        bot_token=$(sed -n 's/^TOKEN="\([A-Za-z0-9_:-]*\)"$/\1/p' /etc/vps-manager/telegram_bot/config.env)
        admin_id=$(sed -n 's/^ADMIN="\([0-9]*\)"$/\1/p' /etc/vps-manager/telegram_bot/config.env)
    fi
    if [[ -n "$bot_token" && -n "$admin_id" ]]; then
        read -r -p "Trocar o token ou o ID do administrador? [s/N] " trocar
        if [[ "$trocar" =~ ^[sS]$ ]]; then bot_token=""; admin_id=""; fi
    fi
    if [[ -z "$bot_token" || -z "$admin_id" ]]; then
        echo ""
        echo -e "${AMARELO}1. Token do BotFather (formato: 123456789:ABCdef...):${RESET}"
        echo -e "${AMARELO}   Cole o token e pressione Enter:${RESET}"
        read -rs bot_token || true
        bot_token="$(echo "${bot_token:-}" | tr -d '[:space:][:cntrl:]')"

        echo ""
        echo -e "${AMARELO}2. Seu ID numerico do Telegram (Admin):${RESET}"
        read -r -p "ID Admin: " admin_id || true
        admin_id="$(echo "${admin_id:-}" | tr -d '[:space:][:cntrl:]')"
    fi

    if [ -z "${bot_token:-}" ] || ! [[ "$bot_token" =~ ^[0-9]{6,12}:[A-Za-z0-9_-]{30,}$ ]]; then
        echo -e "${VERMELHO}Token invalido.${RESET}"; sleep 2; return 1
    fi
    if [ -z "${admin_id:-}" ] || ! [[ "$admin_id" =~ ^[0-9]+$ ]]; then
        echo -e "${VERMELHO}ID Admin invalido.${RESET}"; sleep 2; return 1
    fi

    if ! id -u botxray >/dev/null 2>&1; then
        useradd --system --no-create-home --shell /usr/sbin/nologin botxray
    fi

    install -d -m 0750 -o root -g botxray /opt/XrayTools
    touch /opt/XrayTools/users.db
    chown root:botxray /opt/XrayTools/users.db
    chmod 0640 /opt/XrayTools/users.db
    local policy
    policy=$(mktemp)
    printf '%s\n' 'botxray ALL=(root) NOPASSWD: /etc/vps-manager/core/xray/provision ""' > "$policy"
    visudo -cf "$policy"
    install -m 0440 "$policy" /etc/sudoers.d/vps-manager-bot
    rm "$policy"
    umask 077

    # --- ENVIRONMENTFILE ---
    printf 'BOT_TOKEN=%s\nADMIN_ID=%s\n' "$bot_token" "$admin_id" > "$ENV_FILE"
    chmod 0640 "$ENV_FILE"
    chown root:botxray "$ENV_FILE"
    echo -e "${VERDE}Credenciais salvas em ${ENV_FILE}${RESET}"

    # --- VENV COM VERSÕES FIXADAS (RECRIA SE INCOMPLETO) ---
    if ! "$VENV/bin/python" -m pip --version >/dev/null 2>&1; then
        rm -rf "$VENV"
        python3 -m venv "$VENV"
    fi
    echo "Instalando dependencias Python..."
    "$VENV/bin/python" -m pip install --quiet --no-cache-dir \
        "python-telegram-bot==20.7" \
        "requests==2.31.0" >>"$LOG_FILE" 2>&1

    # A conta do serviço pode ler a aplicação e executar o interpretador.
    chmod -R g+rX "$VENV"
    chgrp -R botxray "$VENV"
    # Instala a nova entrada de forma atômica, inclusive se a origem já for o destino.
    install -d -m 0755 "$BOT_DIR"
    _publish_file "$BOT_SOURCE" "$BOT_DIR/botvpsmanager.py" 0644
    _publish_file "$ACCOUNTS_SOURCE" "$BOT_DIR/xray_accounts.py" 0644
    _publish_file "$PROVISION_SOURCE" "$BOT_DIR/provision" 0755

    # --- SYSTEMD SERVICE ---
    cat > "$UNIT" << SVCEOF
[Unit]
Description=VPS-MANAGER Bot Oficial do Telegram
After=network.target

[Service]
Type=simple
User=botxray
Group=botxray

WorkingDirectory=/opt/XrayTools
EnvironmentFile=/opt/XrayTools/.bot_env
ExecStart=$VENV/bin/python /etc/vps-manager/core/xray/botvpsmanager.py
Restart=always
RestartSec=10
PrivateTmp=true

[Install]
WantedBy=multi-user.target
SVCEOF

    systemctl daemon-reload
    local legacy_active=0
    if [[ "$legacy" == 1 ]]; then
        if systemctl is-active --quiet vps-bot.service; then legacy_active=1; fi
        systemctl stop vps-bot.service || return 1
    fi

    echo ""
    if systemctl restart botxray && _wait_service_active botxray && systemctl enable botxray; then
        if [[ "$legacy_enabled" == 1 ]]; then systemctl disable vps-bot.service || return 1; fi
        echo -e "${VERDE}Serviço iniciado. No Telegram, abra a conversa privada e toque em Iniciar.${RESET}"
    else
        systemctl disable --now botxray.service || true
        if [[ "$legacy_active" == 1 ]]; then systemctl start vps-bot.service || true; fi
        echo -e "${AMARELO}O bot oficial não iniciou. Verifique os logs.${RESET}"
    fi

    echo ""
    read -rp "Pressione ENTER para voltar ao Gerenciador..."
}

# ==========================================
# FUNÇÕES DE GERENCIAMENTO
# ==========================================
func_start_bot() {
    echo -e "\nIniciando o Bot..."
    systemctl enable botxray >/dev/null 2>&1 || true
    systemctl start  botxray >/dev/null 2>&1 || true
    if _wait_service_active botxray; then
        echo -e "${VERDE}✅ Bot iniciado e rodando!${RESET}"
    else
        echo -e "${VERMELHO}❌ Falha ao iniciar o Bot. Verifique os logs.${RESET}"
    fi
    sleep 2
}

func_stop_bot() {
    echo -e "\nParando o Bot..."
    systemctl stop    botxray >/dev/null 2>&1 || true
    systemctl disable botxray >/dev/null 2>&1 || true
    sleep 1
    echo -e "${AMARELO}⛔ Bot desligado e desativado da inicialização.${RESET}"
    sleep 2
}

func_view_logs() {
    clear
    echo -e "${AZUL}==================================================${RESET}"
    echo -e "${AMARELO}   LOGS DO BOT (AO VIVO) - Pressione CTRL+C    ${RESET}"
    echo -e "${AZUL}==================================================${RESET}"
    journalctl -u botxray -f || true
}

# ==========================================
# MENU PRINCIPAL DO GERENCIADOR
# ==========================================
bot_menu_screen() {
    local state='NÃO INSTALADO' VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local install_label='INSTALAR OU ATUALIZAR BOT' logs_label='VER LOGS EM TEMPO REAL'
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then printf '\e[H\e[2J'; fi
    if [[ -f $UNIT ]]; then
        if systemctl is-active --quiet botxray 2>/dev/null; then
            state='ATIVO E RODANDO'
        else
            state='PARADO / DESATIVADO'
        fi
    fi
    if declare -F vmt_main_options >/dev/null; then
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'BOT OFICIAL DO VPS-MANAGER'
        if (( VMT_FRAME_WIDTH > 0 && VMT_FRAME_WIDTH < 37 )); then
            vmt_submenu_info 'STATUS DO BOT'
            vmt_submenu_info "$state"
            install_label='INSTALAR / ATUALIZAR'
            logs_label='LOGS EM TEMPO REAL'
        else
            vmt_submenu_info "STATUS DO BOT: $state"
        fi
        if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
        vmt_main_options \
            1 "$install_label" \
            2 'LIGAR BOT' \
            3 'DESLIGAR BOT' \
            4 "$logs_label" \
            0 'VOLTAR'
        vmt_prompt
    else
        printf 'BOT OFICIAL DO VPS-MANAGER\nSTATUS DO BOT: %s\n\n' "$state"
        printf ' [01] . INSTALAR OU ATUALIZAR BOT\n [02] . LIGAR BOT\n [03] . DESLIGAR BOT\n'
        printf ' [04] . VER LOGS EM TEMPO REAL\n [00] . VOLTAR\n\nVPS › Digite a opção: '
    fi
    IFS= read -r opt || return 1
    if declare -F vmt_after_box_input >/dev/null; then vmt_after_box_input; fi
}

while true; do
    bot_menu_screen || exit 0
    case "${opt:-}" in
        1|01) func_install_bot ;;
        2|02) func_start_bot ;;
        3|03) func_stop_bot ;;
        4|04) func_view_logs ;;
        0|00) exit 0 ;;
        *) echo -e "${VERMELHO}Opção inválida!${RESET}"; sleep 1 ;;
    esac
done
