#!/usr/bin/env bash

hcr_turbo_manage() {
    local port
    port=$(hcr_turbo_managed_port) || { echo 'UNIDADE AUSENTE OU MODIFICADA.' >&2; return 1; }
    case "$1" in
        start)
            if systemctl is-active --quiet hcr-turbo.service; then
                echo 'HCR FORJADO JÁ ESTÁ EM EXECUÇÃO.'
                return 0
            fi
            hcr_turbo_port_free "$port" && systemctl start hcr-turbo.service ;;
        stop) systemctl stop hcr-turbo.service ;;
        status) systemctl status hcr-turbo.service --full --no-pager ;;
        logs) journalctl -u hcr-turbo.service -n 30 --full --no-pager ;;
        *) return 2 ;;
    esac
}

hcr_forjado_row() {
    local label=$1 style=$2 prefix=${3:-} width=36
    printf '%s│%s  %s%s%s%s%s%*s%s│%s\n' "$border" "$reset" "$gold" "$prefix" "$style" "$label" "$reset" "$((width - ${#prefix} - ${#label}))" '' "$border" "$reset"
}

hcr_forjado_header() {
    local current='' estado='NÃO INSTALADO' porta='—' destino='—' state_color=$gold
    if current=$(hcr_turbo_managed_port); then
        porta="127.0.0.1:$current"; destino='127.0.0.1:22'
        if systemctl is-active --quiet hcr-turbo.service; then
            estado='EM EXECUÇÃO'; state_color=$green
        elif systemctl is-failed --quiet hcr-turbo.service; then
            estado='FALHOU'; state_color=$red
        else
            estado='PARADO'
        fi
    fi
    printf '%s╭──────────────────────────────────────╮%s\n' "$border" "$reset"
    hcr_forjado_row 'VPS-MANAGER  /  PROTOCOLOS' "$white"
    hcr_forjado_row 'HCR FORJADO' "$gold"
    printf '%s├──────────────────────────────────────┤%s\n' "$border" "$reset"
    hcr_forjado_row "ESTADO: $estado" "$state_color"
    hcr_forjado_row "PORTA: $porta" "$white"
    hcr_forjado_row "SSH LOCAL: $destino" "$white"
    printf '%s├──────────────────────────────────────┤%s\n' "$border" "$reset"
    hcr_forjado_row 'INSTALAR AUTOMATICAMENTE' "$white" '1. '
    hcr_forjado_row 'INICIAR' "$white" '2. '
    hcr_forjado_row 'PARAR E LIBERAR PORTA' "$white" '3. '
    hcr_forjado_row 'VER STATUS' "$white" '4. '
    hcr_forjado_row 'VER LOGS' "$white" '5. '
    hcr_forjado_row 'INSTALAR VIA ZIP LOCAL' "$white" '6. '
    hcr_forjado_row 'ALTERAR PORTA LOCAL' "$white" '7. '
    hcr_forjado_row 'DESINSTALAR HCR FORJADO' "$red" '8. '
    hcr_forjado_row 'VOLTAR PARA PROTOCOLOS' "$white" '0. '
    printf '%s╰──────────────────────────────────────╯%s\n\n' "$border" "$reset"
}

hcr_turbo_lab_menu() {
    local choice zip port
    local gold='' white='' border='' green='' red='' reset=''
    if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
        gold=$'\033[1;93m'; white=$'\033[1;97m'; border=$'\033[1;90m'
        green=$'\033[1;92m'; red=$'\033[1;91m'; reset=$'\033[0m'
    fi
    while true; do
        [[ ! -t 1 ]] || printf '\033[H\033[2J'
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            hcr_forjado_header
        )
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
        case "$choice" in
            1) IFS= read -r -p 'PORTA LOCAL (80 A 65535) [18880]: ' port || return 0
               hcr_turbo_install "" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            2) hcr_turbo_manage start || : ;;
            3) hcr_turbo_manage stop || : ;;
            4) hcr_turbo_manage status || : ;;
            5) hcr_turbo_manage logs || : ;;
            6) IFS= read -r -p 'CAMINHO DO ZIP: ' zip || return 0
               [[ -n $zip ]] || continue
               IFS= read -r -p 'PORTA LOCAL (80 A 65535) [18880]: ' port || return 0
               hcr_turbo_install "$zip" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            7) IFS= read -r -p 'NOVA PORTA LOCAL (80 A 65535): ' port || return 0
               hcr_turbo_change_port "$port" || : ;;
            8) hcr_turbo_uninstall || : ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    source "$(dirname -- "${BASH_SOURCE[0]}")/install.sh" || exit 1
    hcr_turbo_lab_menu
fi
