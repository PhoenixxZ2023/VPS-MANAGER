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
    VMT_A= VMT_B= VMT_D= VMT_OK= VMT_WARN= VMT_RESET= VMT_TEXT= VMT_LINE=
    if [[ -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR+x} ]]; then
        VMT_B=$'\e[1m' VMT_D=$'\e[90m' VMT_OK=$'\e[1;32m' VMT_WARN=$'\e[1;31m' VMT_RESET=$'\e[0m'
        case $VMT_THEME in
            grade) VMT_A=$'\e[1;35m';;
            classico) VMT_A=$'\e[1;33m';;
            *)
                VMT_A=$'\e[1;38;5;80m' VMT_TEXT=$'\e[38;5;255m' VMT_D=$'\e[38;5;109m'
                VMT_OK=$'\e[1;38;5;114m' VMT_LINE=$'\e[38;5;60m'
                ;;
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
    printf '%s%s%s\n' "${VMT_LINE:-$VMT_D}" "${sep// /─}" "$VMT_RESET"
}

vmt_header() {
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]]; then
        local width=$((VMT_COLS - 4)) span title
        (( width > 72 )) && width=72
        title="VPS-MANAGER  /  $(vmt_theme_name "$VMT_THEME")"
        printf -v span '%*s' "$width" ''
        printf '%s╭%s╮%s\n' "$VMT_LINE" "${span// /─}" "$VMT_RESET"
        printf '%s│%s %s%s%s%*s%s│%s\n' "$VMT_LINE" "$VMT_RESET" "$VMT_A" "$title" "$VMT_RESET" \
            "$((width - 1 - ${#title}))" '' "$VMT_LINE" "$VMT_RESET"
        printf '%s╰%s╯%s\n' "$VMT_LINE" "${span// /─}" "$VMT_RESET"
        [[ ${VMT_SCREEN:-} == main ]] || printf ' %s%s%s\n' "$VMT_B$VMT_TEXT" "$1" "$VMT_RESET"
        return 0
    fi
    printf '\n%sVPS-MANAGER%s  /  %s\n' "$VMT_A" "$VMT_RESET" "$(vmt_theme_name "$VMT_THEME")"
    printf '%s%s%s\n' "$VMT_B" "$1" "$VMT_RESET"
    vmt_rule
}

vmt_heading() {
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]]; then
        vmt_rule
        printf ' %s%s%s\n' "$VMT_A" "$1" "$VMT_RESET"
        return 0
    fi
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
            ciano)
                [[ $colour != "$VMT_WARN" || -z $VMT_WARN ]] && colour=$VMT_B$VMT_TEXT
                if [[ ${VMT_SCREEN:-} == main && $VMT_COLS -ge 36 ]]; then
                    printf ' %s%2s%s   %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET"
                else
                    printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET"
                fi;;
            classico) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            *) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
        esac
    done
}

vmt_prompt() {
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]]; then
        vmt_rule
        printf ' %sVPS ›%s %s%s%s ' "$VMT_A" "$VMT_RESET" "$VMT_TEXT" \
            "$(vmt_lang 'DIGITE A OPÇÃO:' 'ESCRIBA LA OPCIÓN:' 'ENTER AN OPTION:')" "$VMT_RESET"
        return 0
    fi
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
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 36 && ${VMT_SCREEN:-} =~ ^(main|protocolos)$ ]]; then
        local icon=○ width ports=$VMT_PORTS
        [[ $VMT_RESULT != ON ]] || icon=●
        [[ $VMT_RESULT != '?' ]] || icon='·'
        width=$(vmt_status_width)
        (( width + 8 + ${#ports} < VMT_COLS )) || ports=''
        printf ' %s%-*s%s %s%s %-3s%s  %s%s%s\n' "$VMT_TEXT" "$width" "$label" "$VMT_RESET" \
            "$colour" "$icon" "$VMT_RESULT" "$VMT_RESET" "$VMT_TEXT" "$ports" "$VMT_RESET"
        [[ -n $ports ]] || printf '   %s↳ %s%s\n' "$VMT_TEXT" "$VMT_PORTS" "$VMT_RESET"
    elif (( VMT_COLS >= 40 )); then
        printf ' %-17s %s%-3s%s  %s\n' "$label" "$colour" "$VMT_RESULT" "$VMT_RESET" "$VMT_PORTS"
    else
        printf ' %s: %s%s%s %s\n' "$label" "$colour" "$VMT_RESULT" "$VMT_RESET" "$VMT_PORTS"
    fi
}

vmt_status_width() {
    local width=$((VMT_COLS - 24))
    (( width >= 18 )) || width=18
    (( width <= 42 )) || width=42
    printf '%s' "$width"
}

vmt_connections() {
    local title
    title=$(vmt_lang 'STATUS DAS CONEXÕES' 'ESTADO DE CONEXIONES' 'CONNECTION STATUS')
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 36 ]]; then
        local left column
        column=$(vmt_status_width)
        vmt_rule
        if (( ${#title} <= column )); then left=$title; else
            printf ' %s%s%s\n' "$VMT_A" "$title" "$VMT_RESET"
            left=$(vmt_lang 'PROTOCOLO' 'PROTOCOLO' 'PROTOCOL')
        fi
        printf ' %s%s%*s%s %s%-6s %s%s\n' "$VMT_A" "$left" "$((column - ${#left}))" '' "$VMT_RESET" "$VMT_D" \
            "$(vmt_lang 'ESTADO' 'ESTADO' 'STATE')" "$(vmt_lang 'PORTA' 'PUERTO' 'PORT')" "$VMT_RESET"
        vmt_rule
    else
        vmt_heading "$title"
    fi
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

vmt_compact_value() {
    local label=$1 value=$2 max
    max=$((VMT_COLS - ${#label} - 5))
    (( max >= 2 )) || return 0
    value=${value//$'\r'/}; value=${value//$'\n'/ }
    if (( ${#value} > max )); then value="${value:0:max-1}…"; fi
    printf ' %s%s:%s %s%s%s\n' "$VMT_D" "$label" "$VMT_RESET" "$VMT_TEXT" "$value" "$VMT_RESET"
}

vmt_main_ciano() {
    local state icon colour ssh stats online uptime=''
    vmt_snapshot
    vmt_state ssh.service sshd.service ssh.socket
    state=$VMT_RESULT colour=$VMT_D icon=○
    case $state in
        ON) colour=$VMT_OK icon=●;;
        '?') icon='·';;
    esac
    ssh="SSH $state $VMT_PORTS"
    stats="CPU $CPU_PER%"
    online="$(vmt_lang 'USUÁRIOS ONLINE' 'USUARIOS EN LÍNEA' 'USERS ONLINE'): $CONECTADOS"
    printf ' %s%s%s\n' "$VMT_D" "$(vmt_lang 'VISÃO GERAL' 'RESUMEN' 'OVERVIEW')" "$VMT_RESET"
    vmt_rule
    printf ' %s%s %s%s    %s%s%s' "$colour" "$icon" "$ssh" "$VMT_RESET" "$VMT_B$VMT_TEXT" "$stats" "$VMT_RESET"
    if (( ${#ssh} + ${#stats} + ${#online} + 12 < VMT_COLS )); then printf '    '; else printf '\n '; fi
    printf '%s%s%s\n' "$VMT_B$VMT_TEXT" "$online" "$VMT_RESET"
    uptime=$(awk '{n=int($1/3600); printf "%dd %02dh",int(n/24),n%24}' /proc/uptime 2>/dev/null) || :
    printf ' %sRAM %s%% · %s %s%s%s\n' "$VMT_D" "$RAM_PER" "$(vmt_lang 'DISCO' 'DISCO' 'DISK')" "$DISK_PER" "${uptime:+ · $uptime}" "$VMT_RESET"
    vps_ssh_online_summary "$SSH_ONLINE_ROWS"
    vmt_connections
    vmt_group "$(vmt_lang 'MENU PRINCIPAL' 'MENÚ PRINCIPAL' 'MAIN MENU')" \
        1 "$(vmt_lang 'GESTÃO DE USUÁRIOS SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')" \
        2 "$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')" \
        6 "$(vmt_lang 'ATUALIZAR SCRIPT' 'ACTUALIZAR SCRIPT' 'UPDATE SCRIPT')" \
        8 "$(vmt_lang 'FERRAMENTAS E SISTEMA' 'HERRAMIENTAS Y SISTEMA' 'TOOLS & SYSTEM')" \
        9 "$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')"
    vmt_group "$(vmt_lang 'OUTRAS OPÇÕES' 'OTRAS OPCIONES' 'MORE OPTIONS')" \
        3 "$(vmt_lang 'CONFIGURAR BANNER HTML' 'CONFIGURAR BANNER HTML' 'CONFIGURE HTML BANNER')" \
        4 "$(vmt_lang 'MONITOR DE PORTAS' 'MONITOR DE PUERTOS' 'PORT MONITOR')" \
        5 "$(vmt_lang 'GERENCIAR PAINEL WEB' 'GESTIONAR PANEL WEB' 'MANAGE WEB PANEL')" \
        7 "$(vmt_lang 'INSTALAR CHECKUSER MULTI-APP' 'INSTALAR CHECKUSER MULTI-APP' 'INSTALL CHECKUSER MULTI-APP')" \
        88 "$(vmt_lang 'DESINSTALAR SCRIPT' 'DESINSTALAR SCRIPT' 'UNINSTALL SCRIPT')" \
        0 "$(vmt_lang 'SAIR' 'SALIR' 'EXIT')"
    vmt_heading "$(vmt_lang 'DADOS DA VPS' 'DATOS DEL VPS' 'VPS DETAILS')"
    vmt_compact_value "$(vmt_clean_label "$M_CREATED")" "$USERS_CREADOS"
    vmt_compact_value 'SO' "$OS"
    vmt_compact_value 'IP' "$IP"
    vmt_compact_value "$(vmt_lang 'DOMÍNIO' 'DOMINIO' 'DOMAIN')" "$(vmt_clean_label "$SUBDOMINIO")"
}

vmt_main_view() {
    local VMT_SCREEN=main show2
    vmt_init
    vmt_header "$(vmt_lang 'MENU PRINCIPAL' 'MENÚ PRINCIPAL' 'MAIN MENU')"
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 36 ]]; then
        vmt_main_ciano
        return
    fi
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
