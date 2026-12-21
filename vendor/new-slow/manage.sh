#!/usr/bin/env bash
set -uo pipefail

# Resolve links para /usr/local/bin/slow-menu encontrar a pasta de instalação.
SOURCE_FILE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE_FILE" ]]; do
    SOURCE_DIR="$(CDPATH='' cd -P -- "$(dirname -- "$SOURCE_FILE")" && pwd)" || exit 1
    LINK_TARGET="$(readlink -- "$SOURCE_FILE")" || exit 1
    case "$LINK_TARGET" in
        /*) SOURCE_FILE="$LINK_TARGET" ;;
        *) SOURCE_FILE="$SOURCE_DIR/$LINK_TARGET" ;;
    esac
done
WORK_DIR="$(CDPATH='' cd -P -- "$(dirname -- "$SOURCE_FILE")" && pwd)" || exit 1
MANAGER_FILE="$WORK_DIR/$(basename -- "$SOURCE_FILE")"
SERVICE="slowdns.service"
INSTALLER="$WORK_DIR/install.sh"
ENV_FILE="$WORK_DIR/slowdns.env"
PUBLIC_KEY="$WORK_DIR/server.pub"
SYSTEMD_UNIT="/etc/systemd/system/$SERVICE"
COMMAND_LINK="/usr/local/bin/slow-menu"

# Usa cores em terminais interativos e mantém a leitura em registros e redirecionamentos.
C_RESET=''; C_BOLD=''; C_RED=''; C_GREEN=''; C_YELLOW=''; C_BLUE=''; C_CYAN=''; C_MAGENTA=''; C_WHITE=''; C_AQUA=''
if [[ -t 1 ]] && command -v tput >/dev/null 2>&1; then
    COLOR_COUNT="$(tput colors 2>/dev/null || printf '0')"
    if [[ "$COLOR_COUNT" =~ ^[0-9]+$ ]] && (( COLOR_COUNT >= 8 )); then
        C_RESET="$(tput sgr0)"
        C_BOLD="$(tput bold)"
        C_RED="$(tput setaf 1)"
        C_GREEN="$(tput setaf 2)"
        C_YELLOW="$(tput setaf 3)"
        C_BLUE="$(tput setaf 4)"
        C_MAGENTA="$(tput setaf 5)"
        C_CYAN="$(tput setaf 6)"
        C_WHITE="$(tput setaf 7)"
        C_AQUA="$C_CYAN"
        if (( COLOR_COUNT >= 16 )); then
            C_RED="$(tput setaf 9)"
            C_GREEN="$(tput setaf 10)"
            C_YELLOW="$(tput setaf 11)"
            C_BLUE="$(tput setaf 12)"
            C_MAGENTA="$(tput setaf 13)"
            C_CYAN="$(tput setaf 14)"
            C_WHITE="$(tput setaf 15)"
            C_AQUA="$C_CYAN"
        fi
        if (( COLOR_COUNT >= 256 )); then
            C_AQUA="$(tput setaf 51)"
        fi
    fi
fi

fail() { printf '%sErro: %s%s\n' "$C_RED" "$*" "$C_RESET" >&2; return 1; }
info() { printf '%s%s%s\n' "$C_CYAN" "$*" "$C_RESET"; }
success() { printf '%s%s%s\n' "$C_GREEN" "$*" "$C_RESET"; }
warning() { printf '%sAviso: %s%s\n' "$C_YELLOW" "$*" "$C_RESET"; }

require_root() {
    if [[ "$(id -u)" -ne 0 ]]; then
        fail "Execute como root: sudo slow-menu (o sudo bash $MANAGER_FILE)"
        return 1
    fi
}

secure_root_path() {
    local path="$1" owner mode
    [[ -e "$path" && ! -L "$path" ]] || {
        fail "Não existe ou é um link simbólico: $path"
        return 1
    }
    read -r owner mode < <(stat -Lc '%u %a' "$path") || return 1
    [[ "$owner" == 0 && "$mode" =~ ^[0-7]{3,4}$ ]] && (( (8#$mode & 022) == 0 )) || {
        fail "O caminho deve pertencer a root e não permitir gravação pelo grupo nem por outros: $path"
        return 1
    }
}

secure_base() {
    secure_root_path "$WORK_DIR" && secure_root_path "$MANAGER_FILE"
}

read_setting() {
    local wanted="$1" line value
    [[ -f "$ENV_FILE" && ! -L "$ENV_FILE" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            "$wanted"=*)
                value="${line#*=}"
                if [[ "$value" == \"*\" && ${#value} -ge 2 ]]; then
                    value="${value:1:${#value}-2}"
                fi
                printf '%s' "$value"
                return 0
                ;;
        esac
    done < "$ENV_FILE"
    return 1
}

validate_installation() {
    [[ -f "$ENV_FILE" ]] || { fail "Não encontrei a configuração $ENV_FILE"; return 1; }
    [[ -f "$INSTALLER" ]] || { fail "Não encontrei install.sh junto de slow-menu"; return 1; }
    secure_root_path "$ENV_FILE" && secure_root_path "$INSTALLER"
}

confirm() {
    local answer
    read -r -p "${C_YELLOW}$1 [digite SIM para confirmar]: ${C_RESET}" answer || return 1
    [[ "$answer" == SIM ]]
}

service_action() {
    local action="$1"
    systemctl "$action" "$SERVICE" || {
        fail "Não foi possível concluir a ação $action. Consulte: journalctl -u $SERVICE -n 80 --no-pager"
        return 1
    }
    success "Ação concluída: $action $SERVICE"
    if [[ "$action" == start || "$action" == restart ]]; then
        systemctl is-active --quiet "$SERVICE" && success 'Estado: activo' || warning 'o serviço não está ativo.'
    fi
}

show_status() {
    info 'Estado de slowdns.service:'
    systemctl --no-pager --full status "$SERVICE" || true
}

show_ports() {
    local listener domain upstream
    listener="$(read_setting SLOWDNS_UDP_ADDR 2>/dev/null || true)"
    domain="$(read_setting SLOWDNS_DOMAIN 2>/dev/null || true)"
    upstream="$(read_setting SLOWDNS_UPSTREAM_ADDR 2>/dev/null || true)"
    printf '\n%bConfiguração do SlowDNS%b\n' "$C_BOLD$C_CYAN" "$C_RESET"
    printf '  Escuta UDP:   %s\n' "${listener:-indisponível}"
    printf '  Domínio:      %s\n' "${domain:-indisponível}"
    printf '  Destino:      %s\n' "${upstream:-indisponível}"
    printf '\n%bPortas em escuta na VPS (TCP/UDP):%b\n' "$C_BOLD$C_BLUE" "$C_RESET"
    if command -v ss >/dev/null 2>&1; then
        ss -lntup || true
    else
        warning 'o comando ss não está instalado.'
    fi
    printf '\n%bFirewall UFW:%b\n' "$C_BOLD$C_BLUE" "$C_RESET"
    if command -v ufw >/dev/null 2>&1; then
        ufw status || true
    else
        printf '  O UFW não está instalado. Confira também o firewall do provedor da VPS.\n'
    fi
    warning 'O SlowDNS aceita uma única escuta UDP por instalação. O firewall do provedor não é alterado por este menu.'
}

show_public_key() {
    [[ -f "$PUBLIC_KEY" && ! -L "$PUBLIC_KEY" ]] || {
        fail "Chave pública não encontrada em $PUBLIC_KEY"
        return 1
    }
    info 'Chave pública (pode ser copiada para o HTTP Custom):'
    cat -- "$PUBLIC_KEY"
    warning 'server.key é a chave privada: não é exibida e não deve ser compartilhada.'
}

manage_ufw() {
    local listener port choice
    validate_installation || return 1
    listener="$(read_setting SLOWDNS_UDP_ADDR 2>/dev/null || true)"
    port="${listener##*:}"
    [[ "$port" =~ ^[0-9]{1,5}$ ]] && (( 10#$port >= 1 && 10#$port <= 65535 )) || {
        fail 'Não foi possível identificar a porta UDP configurada'
        return 1
    }
    if ! command -v ufw >/dev/null 2>&1; then
        warning 'O UFW não está instalado. O firewall não será alterado.'
        printf 'Confira também o firewall do provedor da VPS.\n'
        return 0
    fi
    if ! ufw status | grep -q '^Status: active'; then
        warning 'O UFW não está ativo. O firewall não será alterado.'
        printf 'Confira também o firewall do provedor da VPS.\n'
        return 0
    fi
    printf '\n%bPorta configurada: UDP %s%b\n' "$C_BOLD" "$port" "$C_RESET"
    printf '%b1)%b Permitir esta porta UDP no UFW\n' "$C_GREEN" "$C_RESET"
    printf '%b2)%b Remover a regra desta porta UDP no UFW\n' "$C_YELLOW" "$C_RESET"
    printf '%b0)%b Voltar\n' "$C_DIM" "$C_RESET"
    read -r -p "${C_CYAN}Opção: ${C_RESET}" choice || return 1
    case "$choice" in
        1) ufw allow "$port/udp" && success "O UFW permite UDP/$port" ;;
        2)
            if confirm "Remover a regra UFW allow ${port}/udp? Isso pode afetar outros serviços que usem a mesma regra."; then
                ufw --force delete allow "$port/udp" && success "Regra UDP/$port removida" || warning 'não foi possível remover a regra. Consulte ufw status.'
            else
                info 'Cancelado.'
            fi
            ;;
        0) return 0 ;;
        *) warning 'opção inválida.'; return 1 ;;
    esac
}

reconfigure() {
    validate_installation || return 1
    [[ -f "$WORK_DIR/slowdns" || -f "$WORK_DIR/slowdns-amd64" || -f "$WORK_DIR/slowdns-arm64" || -f "$WORK_DIR/slowdns-arm" || -f "$WORK_DIR/slowdns-386" ]] || {
        fail 'Não encontrei o binário SlowDNS junto de install.sh'
        return 1
    }
    info 'O SlowDNS será parado temporariamente. O instalador pedirá novamente IP, porta UDP, domínio e destino.'
    printf 'Os arquivos server.key e server.pub serão preservados. As regras do firewall são gerenciadas separadamente.\n'
    confirm 'Continuar com a reconfiguração?' || { info 'Cancelado.'; return 0; }

    local backup_dir
    backup_dir="$(mktemp -d "$WORK_DIR/.slowdns-manager.XXXXXX")" || return 1
    chmod 0700 "$backup_dir" || { rmdir "$backup_dir"; return 1; }
    if ! cp -p -- "$ENV_FILE" "$backup_dir/slowdns.env.old"; then
        rm -rf -- "$backup_dir"
        fail 'Não foi possível fazer backup da configuração. Nada foi alterado'
        return 1
    fi

    if [[ -f "$SYSTEMD_UNIT" ]]; then
        if ! bash "$INSTALLER" uninstall; then
            rm -rf -- "$backup_dir"
            fail 'Não foi possível remover a unidade com segurança. A configuração foi preservada'
            return 1
        fi
    fi

    if ! mv -- "$ENV_FILE" "$backup_dir/slowdns.env.prompt-backup"; then
        rm -rf -- "$backup_dir"
        fail 'Não foi possível preparar a configuração. Verifique o estado do serviço'
        return 1
    fi

    printf '\nInforme os novos valores no instalador.\n'
    if bash "$INSTALLER" install && systemctl is-active --quiet "$SERVICE"; then
        rm -rf -- "$backup_dir"
        success 'Reconfiguração concluída. As chaves foram preservadas.'
        return 0
    fi

    warning 'a nova configuração não entrou em vigor. O menu tentará restaurar a anterior.'
    if [[ -f "$SYSTEMD_UNIT" ]]; then
        bash "$INSTALLER" uninstall >/dev/null 2>&1 || systemctl stop "$SERVICE" >/dev/null 2>&1 || true
    fi
    rm -f -- "$ENV_FILE"
    if mv -- "$backup_dir/slowdns.env.old" "$ENV_FILE" && bash "$INSTALLER" install; then
        rm -rf -- "$backup_dir"
        success 'A configuração anterior foi restaurada e o serviço está ativo.'
        return 1
    fi
    fail "Não foi possível concluir a restauração. A cópia permanece em $backup_dir/slowdns.env.old"
    printf 'Não apague as chaves. Consulte journalctl -u %s.\n' "$SERVICE" >&2
    return 1
}

purge_everything() {
    local listener port answer resolved_command fragment
    validate_installation || return 1
    case "$WORK_DIR" in
        /opt/slowdns|/opt/slowdns-*|/root/slowdns|/root/slowdns-*|/usr/local/lib/slowdns|/usr/local/lib/slowdns-*) ;;
        *)
            fail "Por segurança, a exclusão completa só é permitida em diretórios dedicados em /opt/slowdns*, /root/slowdns* ou /usr/local/lib/slowdns*. A pasta em uso é $WORK_DIR"
            return 1
            ;;
    esac
    [[ ! -e "$WORK_DIR/.git" ]] || {
    fail 'A pasta contém .git. O repositório não será apagado.'
    return 1
    }
    fragment="$(systemctl show "$SERVICE" --property=FragmentPath 2>/dev/null || true)"
    fragment="${fragment#FragmentPath=}"
    if [[ -n "$fragment" && "$fragment" != "$SYSTEMD_UNIT" ]]; then
        fail "slowdns.service pertence a outra instalação ($fragment) e não será alterado."
        return 1
    fi
    if [[ -z "$fragment" ]] && systemctl is-active --quiet "$SERVICE"; then
        fail 'slowdns.service está ativo, mas não pertence à unidade esperada. A pasta não será apagada.'
        return 1
    fi
    listener="$(read_setting SLOWDNS_UDP_ADDR 2>/dev/null || true)"
    port="${listener##*:}"
    printf '\n%bEXCLUSÃO COMPLETA%b\n' "$C_BOLD$C_RED" "$C_RESET"
    printf 'O serviço slowdns.service será parado e removido. A pasta %s será apagada por completo,\n' "$WORK_DIR"
    printf 'incluindo configuração, binários, instalador, menu, server.key e server.pub.\n'
    if [[ "$port" =~ ^[0-9]{1,5}$ ]] && (( 10#$port >= 1 && 10#$port <= 65535 )); then
        printf 'Se o UFW estiver ativo, a regra allow UDP/%s também será removida.\n' "$port"
        warning 'Se outro aplicativo usar essa mesma regra UFW, ele também poderá ser afetado.'
    fi
    warning 'Os registros do journal do sistema não serão apagados, pois são compartilhados com outros serviços.'
    read -r -p "Digite exatamente APAGAR TUDO para continuar: " answer || return 1
    [[ "$answer" == 'APAGAR TUDO' ]] || { info 'Cancelado. Nada foi apagado.'; return 0; }

    if [[ -f "$SYSTEMD_UNIT" ]]; then
        bash "$INSTALLER" uninstall || {
            fail 'O instalador não conseguiu remover o serviço. Os arquivos não serão apagados.'
            return 1
        }
    fi
    if [[ "$port" =~ ^[0-9]{1,5}$ ]] && (( 10#$port >= 1 && 10#$port <= 65535 )) && command -v ufw >/dev/null 2>&1 && ufw status | grep -q '^Status: active'; then
        ufw --force delete allow "$port/udp" >/dev/null 2>&1 || warning "Não foi possível remover a regra UFW UDP/$port. Confira manualmente."
    fi
    if [[ -L "$COMMAND_LINK" ]]; then
        resolved_command="$(readlink -f -- "$COMMAND_LINK" 2>/dev/null || true)"
        if [[ "$resolved_command" == "$MANAGER_FILE" ]]; then
            rm -f -- "$COMMAND_LINK"
        fi
    fi
    rm -rf -- "$WORK_DIR" || {
        fail "Não foi possível apagar por completo $WORK_DIR"
        return 1
    }
    success 'Exclusão concluída: serviço, arquivos de instalação, chaves e comando slow-menu removidos.'
    printf 'Os registros do sistema e os arquivos fora da pasta não foram alterados.\n'
}

print_help() {
    cat <<EOF
Gerenciador SlowDNS

Uso:
  sudo bash $MANAGER_FILE       Abre o menu
  sudo slow-menu                Abre o menu após instalar o comando
  bash $MANAGER_FILE --help     Exibe esta ajuda

O menu gerencia slowdns.service e uma escuta UDP. A exclusão completa
apaga a pasta dedicada de instalação e as chaves após confirmação explícita.
EOF
}

menu() {
    local choice
    while true; do
        printf '\n%b%b╔════════════════════════════════════╗%b\n' "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b║        GERENCIADOR SLOWDNS         ║%b\n' "$C_BOLD" "$C_CYAN" "$C_RESET"
        printf '%b%b╚════════════════════════════════════╝%b\n' "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b1)%b %b%bEstado do serviço%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b2)%b %b%bIniciar serviço%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b3)%b %b%bParar serviço%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b4)%b %b%bReiniciar serviço%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b5)%b %b%bVer portas e firewall%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b6)%b %b%bReconfigurar IP, porta, domínio ou destino%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b7)%b %b%bGerenciar a regra UFW da porta UDP do SlowDNS%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b8)%b %b%bVer chave pública%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b9)%b %b%bVer últimos registros%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b10)%b %b%bDesinstalar e apagar tudo (inclui arquivos e chaves)%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        printf '%b%b0)%b %b%bSair%b\n' "$C_BOLD" "$C_AQUA" "$C_RESET" "$C_BOLD" "$C_WHITE" "$C_RESET"
        read -r -p "${C_BOLD}${C_WHITE}Escolha uma opção: ${C_RESET}" choice || return 0
        case "$choice" in
            1) show_status ;;
            2) service_action start ;;
            3) service_action stop ;;
            4) service_action restart ;;
            5) show_ports ;;
            6) reconfigure ;;
            7) manage_ufw ;;
            8) show_public_key ;;
            9) journalctl -u "$SERVICE" -n 80 --no-pager || true ;;
            10) purge_everything; return $? ;;
            0) return 0 ;;
            *) warning 'opção inválida.' ;;
        esac
    done
}

main() {
    case "${1:-}" in
        -h|--help|help) print_help; return 0 ;;
        '') ;;
        *) print_help >&2; return 2 ;;
    esac
    require_root && secure_base || return 1
    menu
}

main "$@"
