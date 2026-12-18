#!/usr/bin/env bash

btun_stack_clear() {
    if [[ -t 1 ]]; then printf '\033[H\033[2J'; fi
}

btun_stack_row() {
    local label=$1 style=$2 prefix=${3:-} prefix_style=${4-$gold} width=38 fill
    fill=$((width - ${#prefix} - ${#label}))
    (( fill >= 0 )) || fill=0
    printf '%s│%s  %s%s%s%s%s%*s%s│%s\n' "$border" "$reset" "$prefix_style" "$prefix" "$style" "$label" "$reset" "$fill" '' "$border" "$reset"
}

btun_stack_frame() {
    local horizontal
    case "${frame_style:-normal}" in
        status) horizontal='━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━' ;;
        logs)   horizontal='┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄' ;;
        *)      horizontal='────────────────────────────────────────' ;;
    esac
    case "$1" in
        top)  printf '%s╭%s╮%s\n' "$border" "$horizontal" "$reset" ;;
        line) printf '%s├%s┤%s\n' "$border" "$horizontal" "$reset" ;;
        end)  printf '%s╰%s╯%s\n\n' "$border" "$horizontal" "$reset" ;;
    esac
}

# Apply the action theme only inside its selector and result screen.
btun_stack_action_theme() {
    case "$1" in
        status) border=$cyan; accent=$cyan ;;
        logs)   border=$magenta; accent=$magenta ;;
    esac
}

btun_stack_title() {
    btun_stack_frame top
    btun_stack_row 'VPS-MANAGER  /  PROTOCOLOS' "$white"
    btun_stack_row 'BTUN COMPLETO 1.0.44' "$gold"
}

btun_stack_service_rows() {
    local type label state details line pid sockets endpoint port access
    local sockets_checked=0 state_color
    for type in ssh-bhttp ssh-xhttp core dt-bhttp dt-xhttp; do
        label=$(btun_stack_profile_label "$type")
        state_color=$gold
        if ! btun_stack_owned_unit "$type"; then
            state='SEM CONFIG.'
        elif ! details=$(systemctl show --no-pager -p ActiveState -p MainPID "$bs_prefix-$type.service" 2>/dev/null); then
            state='SEM STATUS'
        else
            state=; pid=
            while IFS= read -r line; do
                case "$line" in
                    ActiveState=*) state=${line#*=} ;;
                    MainPID=*) pid=${line#*=} ;;
                esac
            done <<< "$details"
            case "$state" in
                active)
                    if (( ! sockets_checked )); then
                        sockets_checked=1
                        sockets=$(ss -H -ltnp 2>/dev/null) || sockets=
                    fi
                    endpoint=
                    if [[ $pid =~ ^[1-9][0-9]*$ ]]; then
                        endpoint=$(awk -v pid="$pid" 'index($0, ",pid=" pid ",") { print $4; exit }' <<< "$sockets")
                    fi
                    port=${endpoint##*:}
                    if btun_stack_port "$port"; then
                        access=
                        case "$endpoint" in
                            127.*|\[::1\]:*) access=' LOCAL' ;;
                            *) if [[ $type == dt-bhttp ]]; then access=' REDE'; fi ;;
                        esac
                        state="ATIVO · TCP $port$access"
                        state_color=$green
                    else
                        state='PORTA INCERTA'
                    fi ;;
                inactive) state='PARADO' ;;
                failed) state='FALHOU'; state_color=$red ;;
                activating) state='INICIANDO' ;;
                deactivating) state='PARANDO' ;;
                *) state='SEM STATUS' ;;
            esac
        fi
        btun_stack_row "$state" "$state_color" "$label: " "$white"
    done
}

btun_stack_header() {
    local state='NÃO INSTALADOS' state_color=$gold
    if btun_stack_owned_dir; then state='INSTALADOS'; state_color=$green; fi
    btun_stack_title
    btun_stack_frame line
    btun_stack_row "BINÁRIOS: $state" "$state_color"
    if [[ $state == INSTALADOS ]]; then
        btun_stack_frame line
        btun_stack_row 'SERVIÇOS E PORTAS TCP' "$white"
        btun_stack_service_rows
    fi
    btun_stack_frame line
    btun_stack_row 'INSTALAR / ATUALIZAR BINÁRIOS' "$white" '1. '
    btun_stack_row 'CONFIGURAR PERFIL / ALTERAR PORTA' "$white" '2. '
    btun_stack_row 'INICIAR PERFIL' "$white" '3. '
    btun_stack_row 'PARAR PERFIL' "$white" '4. '
    btun_stack_row 'VER STATUS' "$cyan" '5. ' "$cyan"
    btun_stack_row 'VER LOGS' "$magenta" '6. ' "$magenta"
    btun_stack_row 'DESINSTALAR BTUN COMPLETO' "$red" '8. '
    btun_stack_row 'VOLTAR PARA PROTOCOLOS' "$white" '0. '
    btun_stack_frame end
}

btun_stack_pick() {
    local value frame_style=${3:-normal} border=$border accent=$gold
    local -n selected=$1
    btun_stack_action_theme "$frame_style"
    while true; do
        btun_stack_clear
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            btun_stack_title
            btun_stack_frame line
            btun_stack_row "$2" "$accent"
            btun_stack_frame line
            btun_stack_row 'BHTTP PARA SSH' "$white" '1. '
            btun_stack_row 'SSH_XHTTP (TLS)' "$white" '2. '
            btun_stack_row 'DTPROTO TCP (LOCAL, PORTA 17300)' "$white" '3. '
            btun_stack_row 'DTPROTO BHTTP (LOCAL / REDE)' "$white" '4. '
            btun_stack_row 'DTPROTO XHTTP (TLS)' "$white" '5. '
            btun_stack_row 'VOLTAR PARA BTUN COMPLETO' "$white" '0. '
            btun_stack_frame end
        )
        IFS= read -r -p 'ESCOLHA UM PERFIL: ' value || return 1
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice value; fi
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
    local profile frame_style=${3:-normal} border=$border accent=$gold
    btun_stack_action_theme "$frame_style"
    btun_stack_clear
    btun_stack_title
    btun_stack_frame line
    btun_stack_row "$1" "$accent"
    if [[ -n ${2:-} ]]; then
        profile=$(btun_stack_profile_label "$2") || return 1
        btun_stack_row "$profile" "$white"
    fi
    btun_stack_frame end
}

btun_stack_menu() (
    local choice type port sshport cert key action label scope
    local gold='' white='' border='' green='' red='' cyan='' magenta='' reset=''
    local bs_dir bs_units bs_pam bs_prefix bs_sig
    btun_stack_paths
    if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
        gold=$'\033[1;93m'; white=$'\033[1;97m'; border=$'\033[1;90m'
        cyan=$'\033[1;96m'; magenta=$'\033[1;95m'
        green=$'\033[1;92m'; red=$'\033[1;91m'; reset=$'\033[0m'
    fi
    while true; do
        btun_stack_clear
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            btun_stack_header
        )
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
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
               sshport=22; cert=; key=; scope=local
               if [[ $type == dt-bhttp ]]; then
                   echo 'LOCAL: só a VPS. REDE: permite acesso ao BHTTP de fora da VPS.'
                   IFS= read -r -p 'PERMITIR ACESSO PELA REDE (SEM TLS)? [s/N]: ' choice || return 0
                   case "$choice" in
                       s|S) scope=external ;;
                       ''|n|N) ;;
                       *) echo 'OPÇÃO INVÁLIDA. PERFIL NÃO ALTERADO.'
                          IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
                          continue ;;
                   esac
               fi
               if [[ $type == ssh-* ]]; then
                   IFS= read -r -p 'PORTA DO SSH LOCAL [22]: ' sshport || return 0
                   sshport=${sshport:-22}
               fi
               if [[ $type == *-xhttp ]]; then
                   IFS= read -r -p 'CERTIFICADO TLS (fullchain.pem): ' cert || return 0
                   IFS= read -r -p 'CHAVE TLS (privkey.pem): ' key || return 0
               fi
               btun_stack_configure "$type" "$port" "$sshport" "$cert" "$key" "$scope" || : ;;
            3|4|5|6)
                case "$choice" in
                    3) action=start; label='INICIAR PERFIL' ;;
                    4) action=stop; label='PARAR PERFIL' ;;
                    5) action=status; label='5. VER STATUS' ;;
                    6) action=logs; label='6. VER LOGS' ;;
                esac
                btun_stack_pick type "$label" "$action" || continue
                btun_stack_action_header "$label" "$type" "$action"
                btun_stack_manage "$action" "$type" || : ;;
            8) btun_stack_action_header 'DESINSTALAR BTUN COMPLETO'
               btun_stack_remove || : ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
)
