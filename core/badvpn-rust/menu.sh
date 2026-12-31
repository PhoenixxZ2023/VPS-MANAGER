#!/bin/bash
# BADVPN PRO MAX (RUST EDITION)
# TODO EM UM: INSTALAÇÃO, GESTÃO, TURBO, OTIMIZAÇÃO UDP E DASHBOARD

REPO_URL="https://github.com/PhoenixxZ2023/badvpn-promax.git"
SERVICE_DIR="/etc/systemd/system"
BIN="/usr/bin/badvpn-udpgw"
LOG="/var/log/badvpn.log"
DASHBOARD="/opt/badvpn-dashboard.py"

function log() { echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> $LOG; }

function banner() {
    clear
    echo -e "\e[1;35m==============================================\e[0m"
    echo -e "\e[1;32m       BADVPN PRO (RUST) – MENU \e[0m"
    echo -e "\e[1;34m           TELEGRAM: @TURBONET2023\e[0m"
    echo -e "\e[1;35m==============================================\e[0m"
}

function check_root() {
    if [[ $EUID -ne 0 ]]; then echo -e "\e[1;31mVOCÊ DEVE EXECUTAR ESTE SCRIPT COMO ROOT!\e[0m"; exit 1; fi
}

function check_installed() { [[ -x "$BIN" ]]; }

# ==================== INSTALAÇÃO ====================
function baixar() { # baixar URL DESTINO
    if command -v curl >/dev/null 2>&1; then curl -fsSL --max-time 60 -o "$2" "$1";
    elif command -v wget >/dev/null 2>&1; then wget -q --timeout=30 -O "$2" "$1";
    else return 1; fi
}

function install_badvpn() {
    banner
    local arch; arch=$(uname -m)
    local base="https://github.com/PhoenixxZ2023/badvpn-promax/releases/download/binario"
    # Caminho rapido: binario pronto, sem apt/pip. So amd64 tem binario na release.
    if [[ "$arch" == "x86_64" || "$arch" == "amd64" ]]; then
        echo -e "\e[1;33mBAIXANDO BINARIO PRONTO...\e[0m"
        if baixar "$base/badvpn-udpgw-linux-amd64" "$BIN.tmp" && [[ -s "$BIN.tmp" ]] \
           && baixar "$base/badvpn-udpgw-linux-amd64.sha256" "$BIN.tmp.sha256" \
           && (cd "$(dirname "$BIN")" && echo "$(cut -d' ' -f1 "$BIN.tmp.sha256")  $(basename "$BIN.tmp")" | sha256sum -c - >/dev/null 2>&1); then
            install -m 0755 "$BIN.tmp" "$BIN"; rm -f "$BIN.tmp" "$BIN.tmp.sha256"
            echo -e "\e[1;32mINSTALACAO DO BADVPN PRO CONCLUIDA!\e[0m"
            log "BADVPN RUST INSTALADO (BINARIO)"
            return
        fi
        rm -f "$BIN.tmp" "$BIN.tmp.sha256"
        echo -e "\e[1;33mBINARIO INDISPONIVEL OU SHA256 NAO CONFERE, COMPILANDO (DEMORA)...\e[0m"
    else
        echo -e "\e[1;33mSEM BINARIO PRONTO PARA $arch, COMPILANDO (DEMORA)...\e[0m"
    fi
    apt update -y >/dev/null 2>&1
    apt install -y build-essential git curl >/dev/null 2>&1
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y >/dev/null 2>&1
    source "$HOME/.cargo/env"
    cd /opt; rm -rf badvpn-promax; git clone $REPO_URL >/dev/null 2>&1; cd badvpn-promax
    cargo build --release >/dev/null 2>&1
    cp target/release/badvpn-udpgw $BIN; chmod +x $BIN
    echo -e "\e[1;32mINSTALACAO DO BADVPN PRO CONCLUIDA!\e[0m"
    log "BADVPN RUST INSTALADO (COMPILADO)"
}

# ==================== GESTÃO DE PORTAS ====================
function add_port() {
    banner
    echo -ne "\e[1;37mPORTA PARA ADICIONAR: \e[0m"
    read port
    [[ ! "$port" =~ ^[0-9]+$ ]] && { echo -e "\e[1;31mPORTA INVÁLIDA!\e[0m"; return; }
cat > ${SERVICE_DIR}/badvpn-${port}.service <<EOF
[Unit]
Description=BADVPN UDPGW (RUST) NA PORTA ${port}
After=network.target
[Service]
ExecStart=${BIN} --listen-addr 127.0.0.1:${port} --max-clients 10000 --max-connections-for-client 10 --client-socket-sndbuf 256000
Nice=-10
Restart=always
LimitNOFILE=120000
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable badvpn-${port}.service >/dev/null 2>&1
    systemctl start badvpn-${port}.service >/dev/null 2>&1
    echo -e "\e[1;32m✔ PORTA ${port} ATIVADA COM CAPACIDADE PARA 10000 CLIENTES.\e[0m"
}

function remove_port() {
    banner
    echo -ne "\e[1;37mPORTA PARA REMOVER: \e[0m"
    read port
    systemctl disable --now badvpn-${port}.service >/dev/null 2>&1
    rm -f ${SERVICE_DIR}/badvpn-${port}.service
    systemctl daemon-reload
    echo -e "\e[1;32m✔ PORTA ${port} REMOVIDA COM SUCESSO.\e[0m"
}

function list_ports() {
    banner
    echo -e "\e[1;34mPORTAS BADVPN ATIVAS:\e[0m"
    ls ${SERVICE_DIR} | grep badvpn | grep -v turbo | sed 's/.service//g'
}

function status_port() {
    banner
    echo -ne "\e[1;37mPORTA: \e[0m"
    read port
    systemctl status badvpn-${port}.service
}

# ==================== OTIMIZAÇÃO KERNEL ====================
function optimize_udp() {
    banner
    echo -e "\e[1;33mAPLICANDO OTIMIZAÇÃO EXTREMA DE REDE UDP (SYSCTL)...\e[0m"
    sysctl -w net.core.rmem_max=67108864
    sysctl -w net.core.wmem_max=67108864
    sysctl -w net.core.netdev_max_backlog=200000
    sysctl -w net.ipv4.udp_rmem_min=32768
    sysctl -w net.ipv4.udp_wmem_min=32768
    sysctl -w net.ipv4.udp_mem="4194304 8388608 16777216"
    sysctl -w net.core.optmem_max=65536
    sysctl -w net.ipv4.tcp_fastopen=3
    sysctl -w net.ipv4.ip_forward=1
cat > /etc/sysctl.d/99-badvpn-udp.conf <<EOF
net.core.rmem_max=67108864
net.core.wmem_max=67108864
net.core.netdev_max_backlog=200000
net.ipv4.udp_rmem_min=32768
net.ipv4.udp_wmem_min=32768
net.ipv4.udp_mem=4194304 8388608 16777216
net.core.optmem_max=65536
net.ipv4.tcp_fastopen=3
net.ipv4.ip_forward=1
EOF
    sysctl --system >/dev/null 2>&1
    echo -e "\e[1;32m✔ OTIMIZAÇÃO APLICADA AO KERNEL!\e[0m"
}

# ==================== MODO TURBO ====================
function modo_turbo_badvpn() {
    banner
    echo -e "\e[1;31m🔥 ATIVANDO MODO TURBO MULTI-THREAD 🔥\e[0m"
    echo -ne "\e[1;37mPORTA TURBO (RECOMENDADO 7300): \e[0m"
    read turbo_port
    optimize_udp 
cat > ${SERVICE_DIR}/badvpn-turbo-${turbo_port}.service <<EOF
[Unit]
Description=BADVPN TURBO (RUST) NA PORTA ${turbo_port}
After=network.target
[Service]
ExecStart=${BIN} --listen-addr 127.0.0.1:${turbo_port} --max-clients 10000 --client-socket-sndbuf 1048576
Nice=-15
Restart=always
LimitNOFILE=120000
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable badvpn-turbo-${turbo_port}.service >/dev/null 2>&1
    systemctl start badvpn-turbo-${turbo_port}.service >/dev/null 2>&1
    echo -e "\e[1;32m✔ MODO TURBO ATIVO NA PORTA ${turbo_port}\e[0m"
}

# ==================== DASHBOARD ====================
function launch_dashboard() {
    banner
    if [[ ! -s "$DASHBOARD" ]]; then
        echo -e "\e[1;31mDASHBOARD NAO INCLUIDO NESTA VERSAO (dashboard.py nao esta na release).\e[0m"
        return
    fi
    pkill -f "python3 $DASHBOARD" >/dev/null 2>&1
    nohup python3 $DASHBOARD >/dev/null 2>&1 &
    sleep 1
    if pgrep -f "python3 $DASHBOARD" >/dev/null 2>&1; then
        echo -e "\e[1;32m✔ DASHBOARD RODANDO! ACESSE: HTTP://<IP_DA_VPS>:8080\e[0m"
    else
        echo -e "\e[1;31mDASHBOARD NAO SUBIU. VERIFIQUE O ARQUIVO $DASHBOARD\e[0m"
    fi
}

function stop_dashboard() {
    banner
    pkill -f "python3 $DASHBOARD" >/dev/null 2>&1
    echo -e "\e[1;32m✔ DASHBOARD PARADO.\e[0m"
}

# ==================== MENU ====================
function menu() {
    clear
    local W=$(tput cols 2>/dev/null || echo 62); (( W > 56 )) && W=56; (( W < 40 )) && W=40; local titulo="BADVPN PRO (RUST) - MENU" esq dir
    esq=$(( (W-4-${#titulo}) / 2 )); dir=$(( W-4-${#titulo}-esq ))
    printf '\e[1;36m┏%s┓\e[0m\n' "$(printf '━%.0s' $(seq 1 $((W-2))))"
    printf '\e[1;36m┃\e[0m \e[1;34;47m%*s%s%*s\e[0m \e[1;36m┃\e[0m\n' "$esq" '' "$titulo" "$dir" ''
    printf '\e[1;36m┣%s┫\e[0m\n' "$(printf '━%.0s' $(seq 1 $((W-2))))"
    local status portas=""
    if [[ -x "$BIN" ]]; then status="INSTALADO"; else status="NAO INSTALADO"; fi
    local u
    for u in /etc/systemd/system/badvpn-*.service /etc/systemd/system/badvpn-turbo-*.service; do
        [[ -e "$u" ]] || continue
        local nome=${u##*/}; nome=${nome%.service}
        if systemctl is-active --quiet "$nome" 2>/dev/null; then
            portas="${portas:+$portas, }${nome#badvpn-}"
        fi
    done
    [[ -z "$portas" ]] && portas="nenhuma"
    printf '\e[1;36m┃\e[0m \e[1;97mSTATUS: %-*s\e[0m \e[1;36m┃\e[0m\n' "$((W-12))" "$status"
    printf '\e[1;36m┃\e[0m \e[1;97mPORTAS ATIVAS: %-*s\e[0m \e[1;36m┃\e[0m\n' "$((W-19))" "$portas"
    printf '\e[1;36m┣%s┫\e[0m\n' "$(printf '━%.0s' $(seq 1 $((W-2))))"
    local opcoes=(
        "01|INSTALAR BADVPN (RUST EDITION)"
        "02|ADICIONAR PORTA NORMAL"
        "03|REMOVER PORTA"
        "04|LISTAR PORTAS ATIVAS"
        "05|STATUS DE UMA PORTA"
        "06|VER LOGS DO SISTEMA"
        "07|OTIMIZAR REDE (SYSCTL)"
        "08|ATIVAR MODO TURBO"
        "09|INICIAR DASHBOARD WEB"
        "10|PARAR DASHBOARD WEB"
        "00|SAIR"
    )
    local item num rotulo
    for item in "${opcoes[@]}"; do
        num=${item%%|*}; rotulo=${item#*|}
        printf '\e[1;36m┃\e[0m \e[1;93m[\e[1;96m%s\e[1;93m]\e[0m . \e[1;97m%-*s\e[0m \e[1;36m┃\e[0m\n' "$num" "$((W-11))" "$rotulo"
    done
    printf '\e[1;36m┣%s┫\e[0m\n' "$(printf '━%.0s' $(seq 1 $((W-2))))"
    printf '\e[1;36m┃\e[0m \e[1;36mVPS ›\e[0m  Digite a opção e pressione Enter%*s\e[1;36m┃\e[0m\n' "$((W-42))" ''
    printf '\e[1;36m┗%s┛\e[0m' "$(printf '━%.0s' $(seq 1 $((W-2))))"
    # Cursor dentro da caixa, logo apos o texto do prompt.
    printf '\e[1A\e[43G'
    read op
    printf '\n'
    case $op in
        1|01) install_badvpn ;;
        2|02) check_installed && add_port || echo -e "\e[1;31mINSTALE O BADVPN PRIMEIRO (OPÇÃO 01)\e[0m" ;;
        3|03) remove_port ;;
        4|04) list_ports ;;
        5|05) status_port ;;
        6|06) less $LOG ;;
        7|07) optimize_udp ;;
        8|08) check_installed && modo_turbo_badvpn || echo -e "\e[1;31mINSTALE O BADVPN PRIMEIRO (OPÇÃO 01)\e[0m" ;;
        9|09) launch_dashboard ;;
        10) stop_dashboard ;;
        0|00) exit 0 ;;
        *) echo -e "\e[1;31mOPÇÃO INVÁLIDA!\e[0m" ;;
    esac
    echo ""
    echo -ne "\e[1;37mAPERTE ENTER PARA VOLTAR AO MENU...\e[0m" 
    read
    menu
}

check_root
menu
