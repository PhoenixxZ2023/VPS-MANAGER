#!/usr/bin/env bash
# Renderização e consultas de leitura. Nenhuma ação dos menus mora aqui.

vmt_lang() {
    case "${SYS_LANG:-pt}" in en) printf '%s' "$3";; es) printf '%s' "$2";; *) printf '%s' "$1";; esac
}

vmt_init() {
    local saved='' cols
    if [[ -f /etc/vps-manager/manager-theme && ! -L /etc/vps-manager/manager-theme ]]; then
        IFS= read -r saved < /etc/vps-manager/manager-theme || :
    fi
    case "$saved" in grade|classico) VMT_THEME=$saved;; *) VMT_THEME=ciano;; esac
    cols=${COLUMNS:-}
    if [[ ! $cols =~ ^[1-9][0-9]{0,3}$ && -t 1 ]]; then cols=$(tput cols 2>/dev/null) || cols=; fi
    [[ $cols =~ ^[1-9][0-9]{0,3}$ ]] || cols=48
    VMT_COLS=$cols
    VMT_A= VMT_B= VMT_D= VMT_OK= VMT_WARN= VMT_RESET=
    if [[ -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR+x} ]]; then
        VMT_B=$'\e[1m' VMT_D=$'\e[90m' VMT_OK=$'\e[1;32m' VMT_WARN=$'\e[1;31m' VMT_RESET=$'\e[0m'
        case $VMT_THEME in
            grade) VMT_A=$'\e[1;35m';;
            classico) VMT_A=$'\e[1;33m';;
            *) VMT_A=$'\e[1;36m';;
        esac
    fi
}

vmt_theme_name() {
    case $1 in
        grade) vmt_lang 'GRADE' 'CUADRÍCULA' 'GRID';;
        classico) vmt_lang 'CONSOLE CLÁSSICO' 'CONSOLA CLÁSICA' 'CLASSIC CONSOLE';;
        *) vmt_lang 'CIANO' 'CIAN' 'CYAN';;
    esac
}

vmt_rule() {
    local width=$VMT_COLS sep
    (( width > 76 )) && width=76
    (( width > 4 )) && width=$((width-2))
    printf -v sep '%*s' "$width" ''
    printf '%s%s%s\n' "$VMT_D" "${sep// /─}" "$VMT_RESET"
}

vmt_header() {
    printf '\n%sVPS-MANAGER%s  /  %s\n' "$VMT_A" "$VMT_RESET" "$(vmt_theme_name "$VMT_THEME")"
    printf '%s%s%s\n' "$VMT_B" "$1" "$VMT_RESET"
    vmt_rule
}

vmt_heading() {
    [[ $VMT_THEME == classico ]] && vmt_rule
    printf '\n%s%s%s\n' "$VMT_A" "$1" "$VMT_RESET"
}

vmt_group() {
    local title=$1 n label next_n next_label left right colour cell=38
    shift
    vmt_heading "$title"
    while (( $# >= 2 )); do
        n=$1 label=$2; shift 2
        colour=$VMT_B
        case ${VMT_SCREEN:-}:$n in ssh:2|main:88) colour=$VMT_WARN;; esac
        case $VMT_THEME in
            grade)
                left="[$n] $label"
                if (( VMT_COLS >= 81 && $# >= 2 )); then
                    next_n=$1 next_label=$2
                    right="[$next_n] $next_label"
                    if (( ${#left} <= cell && ${#right} <= cell )) &&
                        [[ ${VMT_SCREEN:-}:$n != ssh:2 && ${VMT_SCREEN:-}:$n != main:88 &&
                           ${VMT_SCREEN:-}:$next_n != ssh:2 && ${VMT_SCREEN:-}:$next_n != main:88 ]]; then
                        printf ' %s%-*s%s │ %s%s%s\n' "$VMT_B" "$cell" "$left" "$VMT_RESET" "$VMT_B" "$right" "$VMT_RESET"
                        shift 2; continue
                    fi
                fi
                printf ' %s[%s]%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            classico) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            *) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
        esac
    done
}

vmt_prompt() {
    printf '\n%sVPS ›%s %s ' "$VMT_A" "$VMT_RESET" "$(vmt_lang 'SELECIONE UMA OPÇÃO:' 'SELECCIONE UNA OPCIÓN:' 'SELECT AN OPTION:')"
}

vmt_save_theme() (
    local selected=$1 dir=/etc/vps-manager temp
    case $selected in ciano|grade|classico) ;; *) return 1;; esac
    umask 077
    temp=$(mktemp "$dir/.manager-theme.XXXXXX") || exit 1
    trap 'rm -f -- "$temp"' EXIT
    printf '%s\n' "$selected" > "$temp" && mv -fT -- "$temp" "$dir/manager-theme"
)

vmt_theme_menu() {
    local opt selected default
    while true; do
        [[ ! -t 1 ]] || clear
        vmt_init
        vmt_header "$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')"
        printf ' %s: %s\n' "$(vmt_lang 'TEMA ATUAL' 'TEMA ACTUAL' 'CURRENT THEME')" "$(vmt_theme_name "$VMT_THEME")"
        default=$(vmt_lang 'PADRÃO' 'PREDETERMINADO' 'DEFAULT')
        vmt_group "$(vmt_lang 'ESCOLHER TEMA' 'ELEGIR TEMA' 'CHOOSE THEME')" \
            1 "$(vmt_theme_name ciano) ($default)" 2 "$(vmt_theme_name grade)" 3 "$(vmt_theme_name classico)" \
            0 "$(vmt_lang 'VOLTAR' 'VOLVER' 'BACK')"
        vmt_prompt
        IFS= read -r opt || return 0
        case $opt in 1) selected=ciano;; 2) selected=grade;; 3) selected=classico;; 0) return 0;; *) continue;; esac
        if vmt_save_theme "$selected"; then return 0; fi
        printf '%s%s%s\n' "$VMT_WARN" "$(vmt_lang 'NÃO FOI POSSÍVEL SALVAR O TEMA.' 'NO SE PUDO GUARDAR EL TEMA.' 'COULD NOT SAVE THE THEME.')" "$VMT_RESET" >&2
        return 1
    done
}

# Uma foto das unidades e dos sockets. Nunca usa porta padrão/configurada
# no lugar de um socket observado nem atribui a porta de outro processo.
vmt_snapshot() {
    declare -gA VMT_STATE=() VMT_PID=() VMT_BIND=()
    local out key value unit='' state='' pid=0 names='' p endpoint port binding
    local -a units=(
        ssh.service sshd.service ssh.socket hcr.service hcr-server.service hcr-turbo.service hcr-gamer.service
        bhttp.service bhttp-dtunnel.service superflash-bhttp.service turboproxy.service
        vps-btun-ssh-bhttp.service vps-btun-ssh-xhttp.service vps-btun-core.service
        vps-btun-dt-bhttp.service vps-btun-dt-xhttp.service btun-bhttp2.service
        xray.service turbo-multiproxy.service wsproxy.service vps-ssh-ws.service
        badvpn-7100.service badvpn-7200.service badvpn-7300.service dropbear.service stunnel4.service
    )
    out=$(LC_ALL=C timeout 2s systemctl show --no-pager -p Id -p Names -p ActiveState -p MainPID "${units[@]}" 2>/dev/null) || :
    while IFS='=' read -r key value; do
        case $key in
            Id) unit=$value;;
            Names) names=$value;;
            ActiveState) state=$value;;
            MainPID) pid=$value;;
            '')
                if [[ -n $unit && -n $state ]]; then
                    local -a aliases=()
                    read -r -a aliases <<< "$names"
                    for unit in "$unit" "${aliases[@]}"; do
                        [[ $unit =~ ^[a-zA-Z0-9_.@:-]+$ ]] || continue
                        VMT_STATE[$unit]=$state
                        [[ $pid =~ ^[1-9][0-9]*$ ]] && VMT_PID[$unit]=$pid
                    done
                fi
                unit='' state='' pid=0 names='';;
        esac
    done <<< "$out"$'\n'
    while read -r p endpoint; do
        [[ $p =~ ^[1-9][0-9]*$ ]] || continue
        port=${endpoint##*:}
        [[ $port =~ ^[0-9]{1,5}$ ]] || continue
        binding=${endpoint%:*}
        case $binding in 127.*|'[::1]'|::1) port="$port*";; esac
        VMT_BIND[$p]="${VMT_BIND[$p]:-} $port"
    done < <(LC_ALL=C timeout 2s ss -H -lntup 2>/dev/null | awk '
        # With TCP and UDP requested: Netid State Recv-Q Send-Q Local Peer Process.
        NF >= 7 {
            owner=$0
            while (match(owner, /pid=[0-9]+,/)) {
                print substr(owner,RSTART+4,RLENGTH-5), $5
                owner=substr(owner,RSTART+RLENGTH)
            }
        }')
}

vmt_state() {
    local unit p port clean seen=0 unknown=0 active=0 limit=0 more=0
    local -a ports=()
    local -A found=()
    for unit in "$@"; do
        case ${VMT_STATE[$unit]:-} in
            active|reloading)
                active=1; p=${VMT_PID[$unit]:-0}
                local -a binds=()
                read -r -a binds <<< "${VMT_BIND[$p]:-}"
                for port in "${binds[@]}"; do
                    clean=${port%\*}
                    if [[ ! ${found[$clean]+set} || $port == "$clean" ]]; then found[$clean]=$port; fi
                done;;
            inactive|failed) seen=1;;
            *) unknown=1;;
        esac
    done
    VMT_RESULT=OFF VMT_PORTS='—'
    if (( active )); then
        VMT_RESULT=ON VMT_PORTS='?'
        if (( ${#found[@]} )); then
            while read -r port; do
                if (( limit < 3 )); then ports+=("${found[$port]}"); ((limit+=1)); else more=1; fi
            done < <(printf '%s\n' "${!found[@]}" | sort -n)
            local IFS=,
            VMT_PORTS="${ports[*]}"
            (( more )) && VMT_PORTS+=' +'
        fi
    elif (( unknown || !seen )); then
        VMT_RESULT='?'
    fi
    return 0
}

vmt_service() {
    local label=$1 colour
    shift
    vmt_state "$@"
    colour=$VMT_D
    [[ $VMT_RESULT != ON ]] || colour=$VMT_OK
    if (( VMT_COLS >= 40 )); then
        printf ' %-17s %s%-3s%s  %s\n' "$label" "$colour" "$VMT_RESULT" "$VMT_RESET" "$VMT_PORTS"
    else
        printf ' %s: %s%s%s %s\n' "$label" "$colour" "$VMT_RESULT" "$VMT_RESET" "$VMT_PORTS"
    fi
}

vmt_connections() {
    vmt_heading "$(vmt_lang 'STATUS DAS CONEXÕES' 'ESTADO DE CONEXIONES' 'CONNECTION STATUS')"
    vmt_service 'BHTTP' bhttp.service bhttp-dtunnel.service superflash-bhttp.service turboproxy.service vps-btun-ssh-bhttp.service
    vmt_service 'BHTTP V2 NATIVO' btun-bhttp2.service
    vmt_service 'HCR 1.0' hcr.service
    vmt_service 'HCR 2.0' hcr-server.service
    vmt_service 'HCR FORJADO' hcr-turbo.service
    vmt_service 'HCR GAMER' hcr-gamer.service
    vmt_service 'SSH XHTTP (BTUN)' vps-btun-ssh-xhttp.service
    vmt_service 'XRAY' xray.service
    vmt_service 'TURBO MULTIPROXY' turbo-multiproxy.service
    if [[ ${VMT_SCREEN:-} == protocolos ]]; then
        vmt_service 'BTUN COMPLETO' vps-btun-core.service vps-btun-dt-bhttp.service vps-btun-dt-xhttp.service
        vmt_service 'WSPROXY' wsproxy.service
        vmt_service 'BADVPN' badvpn-7100.service badvpn-7200.service badvpn-7300.service
    fi
    printf ' %s\n' "$(vmt_lang '* só local · ? não confirmado' '* solo local · ? sin confirmar' '* loopback only · ? unconfirmed')"
}

vmt_clean_label() {
    local s=$1
    s=${s//$'\e[1m'/}; s=${s//$'\e[22m'/}
    printf '%s' "$s"
}

vmt_main_view() {
    local VMT_SCREEN=main show2
    vmt_init
    vmt_header "$(vmt_lang 'MENU PRINCIPAL' 'MENÚ PRINCIPAL' 'MAIN MENU')"
    vmt_heading "$(vmt_lang 'VISÃO GERAL' 'RESUMEN' 'OVERVIEW')"
    vmt_snapshot
    vmt_service 'SSH' ssh.service sshd.service ssh.socket
    printf ' CPU %s%%  |  RAM %s%%  |  %s %s\n' "$CPU_PER" "$RAM_PER" "$(vmt_lang 'DISCO' 'DISCO' 'DISK')" "$DISK_PER"
    printf ' %s: %s  |  %s: %s\n' "$(vmt_clean_label "$M_CREATED")" "$USERS_CREADOS" "$(vmt_clean_label "$M_ACT")" "$CONECTADOS"
    vps_ssh_online_summary "$SSH_ONLINE_ROWS"
    printf ' %s: %s\n %s: %s\n %s: %s\n' "$(vmt_clean_label "$M_OS")" "$OS" "$M_IP" "$IP" "$(vmt_clean_label "$M_DOM")" "$(vmt_clean_label "$SUBDOMINIO")"
    vmt_connections
    show2=$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')
    vmt_group "$(vmt_lang 'ACESSO E PROTOCOLOS' 'ACCESO Y PROTOCOLOS' 'ACCESS & PROTOCOLS')" \
        1 "$(vmt_lang 'GESTÃO DE USUÁRIOS SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')" 2 "$show2" \
        3 "$(vmt_clean_label "$M_OPT3")" 4 "$(vmt_clean_label "$M_OPT4")" 7 "$(vmt_clean_label "$M_OPT7")"
    vmt_group "$(vmt_lang 'MANUTENÇÃO' 'MANTENIMIENTO' 'MAINTENANCE')" \
        5 "$(vmt_clean_label "$M_OPT5")" 6 "$(vmt_clean_label "$M_OPT6")" 8 "$(vmt_clean_label "$M_OPT8")" \
        9 "$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')"
    vmt_group "$(vmt_lang 'SAÍDA' 'SALIDA' 'EXIT')" \
        88 "$(vmt_clean_label "$M_OPT88")" 0 "$(vmt_clean_label "$M_OPT0")"
}

vmt_ssh_view() {
    local VMT_SCREEN=ssh rows count='?' created
    vmt_init
    vmt_header "$(vmt_lang 'GESTÃO DE USUÁRIOS SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')"
    created=$(awk -F: '$3 >= 1000 && $1 != "nobody" {n++} END {print n+0}' /etc/passwd)
    if rows=$(vps_ssh_online_rows); then count=$(awk 'NF {n++} END {print n+0}' <<< "$rows"); fi
    printf ' %s: %s  |  %s: %s\n' "$(vmt_lang 'CADASTRADOS' 'REGISTRADOS' 'REGISTERED')" "$created" "$(vmt_lang 'ONLINE' 'EN LÍNEA' 'ONLINE')" "$count"
    if [[ ${SYS_LANG:-pt} == pt ]]; then
        vmt_group 'CADASTRO E VALIDADE' 1 'CRIAR USUÁRIO SSH' 2 'ELIMINAR USUÁRIO' 3 'RENOVAR USUÁRIO'
        vmt_group 'CONSULTAS' 4 'LISTA DE USUÁRIOS E VENCIMENTOS' 5 'USUÁRIOS ONLINE'
        vmt_group 'CONTROLE DE ACESSO' 6 'ALTERAR LIMITE DE IPS' 7 'BLOQUEAR USUÁRIO SSH' 8 'DESBLOQUEAR USUÁRIO SSH' 9 'AUTOKILL · DESCONECTAR MULTI-LOGINS'
    else
        vmt_group "$(vmt_lang '' 'CUENTAS Y CADUCIDAD' 'ACCOUNTS & EXPIRY')" \
            1 "$(vmt_lang '' 'CREAR USUARIO SSH' 'CREATE SSH USER')" \
            2 "$(vmt_lang '' 'ELIMINAR USUARIO' 'DELETE USER')" 3 "$(vmt_lang '' 'RENOVAR USUARIO' 'RENEW USER')"
        vmt_group "$(vmt_lang '' 'CONSULTAS' 'REPORTS')" \
            4 "$(vmt_lang '' 'USUARIOS Y VENCIMIENTOS' 'USERS & EXPIRY')" 5 "$(vmt_lang '' 'USUARIOS EN LÍNEA' 'ONLINE USERS')"
        vmt_group "$(vmt_lang '' 'CONTROL DE ACCESO' 'ACCESS CONTROL')" \
            6 "$(vmt_lang '' 'CAMBIAR LÍMITE DE IPS' 'CHANGE IP LIMIT')" \
            7 "$(vmt_lang '' 'BLOQUEAR USUARIO SSH' 'BLOCK SSH USER')" \
            8 "$(vmt_lang '' 'DESBLOQUEAR USUARIO SSH' 'UNBLOCK SSH USER')" \
            9 "$(vmt_lang '' 'AUTOKILL · DESCONECTAR MULTILOGIN' 'AUTOKILL · DISCONNECT MULTI-LOGINS')"
    fi
    vmt_group "$(vmt_lang 'NAVEGAÇÃO' 'NAVEGACIÓN' 'NAVIGATION')" 0 "$(vmt_lang 'VOLTAR AO MENU PRINCIPAL' 'VOLVER AL MENÚ PRINCIPAL' 'BACK TO MAIN MENU')"
}
