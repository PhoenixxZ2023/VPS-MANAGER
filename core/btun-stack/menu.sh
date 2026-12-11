#!/usr/bin/env bash

btun_stack_clear() {
    if [[ -t 1 ]]; then printf '\033[H\033[2J'; fi
}

btun_stack_row() {
    local label=$1 style=$2 prefix=${3:-} width=38 fill
    fill=$((width - ${#prefix} - ${#label}))
    (( fill >= 0 )) || fill=0
    printf '%s│%s  %s%s%s%s%s%*s%s│%s\n' "$border" "$reset" "$gold" "$prefix" "$style" "$label" "$reset" "$fill" '' "$border" "$reset"
}

btun_stack_frame() {
    case "$1" in
        top)  printf '%s╭────────────────────────────────────────╮%s\n' "$border" "$reset" ;;
        line) printf '%s├────────────────────────────────────────┤%s\n' "$border" "$reset" ;;
        end)  printf '%s╰────────────────────────────────────────╯%s\n\n' "$border" "$reset" ;;
    esac
}

btun_stack_title() {
    btun_stack_frame top
    btun_stack_row 'VPS-MANAGER  /  PROTOCOLOS' "$white"
    btun_stack_row 'BTUN COMPLETO 1.0.44' "$gold"
}

btun_stack_header() {
    local state='NÃO INSTALADOS' state_color=$gold
    if btun_stack_owned_dir; then state='INSTALADOS'; state_color=$green; fi
    btun_stack_title
    btun_stack_frame line
    btun_stack_row "BINÁRIOS: $state" "$state_color"
    btun_stack_frame line
    btun_stack_row 'INSTALAR / ATUALIZAR BINÁRIOS' "$white" '1. '
    btun_stack_row 'CONFIGURAR PERFIL / ALTERAR PORTA' "$white" '2. '
    btun_stack_row 'INICIAR PERFIL' "$white" '3. '
    btun_stack_row 'PARAR PERFIL' "$white" '4. '
    btun_stack_row 'VER STATUS' "$white" '5. '
    btun_stack_row 'VER LOGS' "$white" '6. '
    btun_stack_row 'DESINSTALAR BTUN COMPLETO' "$red" '8. '
    btun_stack_row 'VOLTAR PARA PROTOCOLOS' "$white" '0. '
    btun_stack_frame end
}

btun_stack_pick() {
    local value
    local -n selected=$1
    while true; do
        btun_stack_clear
        btun_stack_title
        btun_stack_frame line
        btun_stack_row "$2" "$gold"
        btun_stack_frame line
        btun_stack_row 'BHTTP PARA SSH' "$white" '1. '
        btun_stack_row 'SSH_XHTTP (TLS)' "$white" '2. '
        btun_stack_row 'DTPROTO TCP (LOCAL, PORTA 17300)' "$white" '3. '
        btun_stack_row 'DTPROTO BHTTP (LOCAL)' "$white" '4. '
        btun_stack_row 'DTPROTO XHTTP (TLS)' "$white" '5. '
        btun_stack_row 'VOLTAR PARA BTUN COMPLETO' "$white" '0. '
        btun_stack_frame end
        IFS= read -r -p 'ESCOLHA UM PERFIL: ' value || return 1
        [[ $value != 0 ]] || return 1
        if [[ $value == [1-5] ]] && selected=$(btun_stack_type "$value"); then return 0; fi
        echo 'PERFIL INVÁLIDO.'
        IFS= read -r -p 'ENTER PARA VOLTAR...' value || return 1
    done
}

btun_stack_profile_label() {
    case "$1" in
        ssh-bhttp) echo 'BHTTP PARA SSH';;
        ssh-xhttp) echo 'SSH_XHTTP (TLS)';;
        core) echo 'DTPROTO TCP';;
        dt-bhttp) echo 'DTPROTO BHTTP';;
        dt-xhttp) echo 'DTPROTO XHTTP (TLS)';;
        *) return 1;;
    esac
}

btun_stack_action_header() {
    local profile
    btun_stack_clear
    btun_stack_title
    btun_stack_frame line
    btun_stack_row "$1" "$gold"
    if [[ -n ${2:-} ]]; then
        profile=$(btun_stack_profile_label "$2") || return 1
        btun_stack_row "$profile" "$white"
    fi
    btun_stack_frame end
}

btun_stack_menu() (
    local choice type port sshport cert key action label
    local gold='' white='' border='' green='' red='' reset=''
    local bs_dir bs_units bs_pam bs_prefix bs_sig
    btun_stack_paths
    if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
        gold=$'\033[1;93m'; white=$'\033[1;97m'; border=$'\033[1;90m'
        green=$'\033[1;92m'; red=$'\033[1;91m'; reset=$'\033[0m'
    fi
    while true; do
        btun_stack_clear
        btun_stack_header
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        case "$choice" in
            1) btun_stack_action_header 'INSTALAR / ATUALIZAR BINÁRIOS'
               btun_stack_prepare || : ;;
            2) btun_stack_pick type 'CONFIGURAR PERFIL / ALTERAR PORTA' || continue
               btun_stack_action_header 'CONFIGURAR PERFIL / ALTERAR PORTA' "$type"
               port=$(btun_stack_default_port "$type") || continue
               if [[ $type != core ]]; then
                   IFS= read -r -p "PORTA TCP [$port]: " choice || return 0
                   port=${choice:-$port}
               fi
               sshport=22; cert=; key=
               if [[ $type == ssh-* ]]; then
                   IFS= read -r -p 'PORTA DO SSH LOCAL [22]: ' sshport || return 0
                   sshport=${sshport:-22}
               fi
               if [[ $type == *-xhttp ]]; then
                   IFS= read -r -p 'CERTIFICADO TLS (fullchain.pem): ' cert || return 0
                   IFS= read -r -p 'CHAVE TLS (privkey.pem): ' key || return 0
               fi
               btun_stack_configure "$type" "$port" "$sshport" "$cert" "$key" || : ;;
            3|4|5|6)
                case "$choice" in
                    3) action=start; label='INICIAR PERFIL' ;;
                    4) action=stop; label='PARAR PERFIL' ;;
                    5) action=status; label='VER STATUS' ;;
                    6) action=logs; label='VER LOGS' ;;
                esac
                btun_stack_pick type "$label" || continue
                btun_stack_action_header "$label" "$type"
                btun_stack_manage "$action" "$type" || : ;;
            8) btun_stack_action_header 'DESINSTALAR BTUN COMPLETO'
               btun_stack_remove || : ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
)
