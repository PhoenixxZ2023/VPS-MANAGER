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

# Titulo padrao de todos os menus: centralizado, azul, fundo branco total.
vmt_title_bar() {
    local titulo=${1^^} largura=$2 esq dir
    # Emoji ocupa 2 colunas e desalinhava a barra: fora do titulo.
    titulo=$(vmt_sem_emoji "$titulo")
    titulo=${titulo# }; titulo=${titulo% }
    (( ${#titulo} <= largura )) || titulo=${titulo:0:largura}
    esq=$(( (largura-${#titulo}) / 2 )); dir=$(( largura-${#titulo}-esq ))
    local cor=$'\e[1;34;47m' fim=$'\e[0m' texto
    printf -v texto '%*s%s%*s' "$esq" '' "$titulo" "$dir" ''
    printf '%s%s%s' "$cor" "$texto" "$fim"
}

vmt_header() {
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]]; then
        local width=$((VMT_COLS - 4)) span title
        (( width > 72 )) && width=72
        printf -v span '%*s' "$width" ''
        printf '%s╭%s╮%s\n' "$VMT_LINE" "${span// /─}" "$VMT_RESET"
        printf '%s│%s%s%s│%s\n' "$VMT_LINE" "$VMT_RESET" "$(vmt_title_bar "$1" "$width")" "$VMT_LINE" "$VMT_RESET"
        printf '%s╰%s╯%s\n' "$VMT_LINE" "${span// /─}" "$VMT_RESET"
        return 0
    fi
    printf '\n%s\n' "$(vmt_title_bar "$1" 60)"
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
    if (( ${VMT_SUBMENU:-0} && ${VMT_FRAME_WIDTH:-0} > 0 )); then
        vmt_box_border ┣ ┫
        vmt_submenu_row "$title" '' "$VMT_A"
        while (( $# >= 2 )); do
            colour=$VMT_B$VMT_TEXT
            [[ ${VMT_SCREEN:-}:$1 != ssh:2 ]] || colour=$VMT_WARN
            vmt_submenu_choice "$1" "$2" "$colour"
            shift 2
        done
        return 0
    fi
    vmt_heading "$title"
    if [[ ${VMT_SCREEN:-} == main ]]; then
        vmt_main_options "$@"
        return 0
    fi
    while (( $# >= 2 )); do
        n=$1 label=$2; shift 2
        colour=$VMT_B
        case ${VMT_SCREEN:-}:$n in ssh:2) colour=$VMT_WARN;; esac
        case $VMT_THEME in
            grade)
                left="[$n] $label"
                if (( VMT_COLS >= 81 && $# >= 2 )); then
                    next_n=$1 next_label=$2
                    right="[$next_n] $next_label"
                    if (( ${#left} <= cell && ${#right} <= cell )) &&
                        [[ ${VMT_SCREEN:-}:$n != ssh:2 &&
                           ${VMT_SCREEN:-}:$next_n != ssh:2 ]]; then
                        printf ' %s%-*s%s │ %s%s%s\n' "$VMT_B" "$cell" "$left" "$VMT_RESET" "$VMT_B" "$right" "$VMT_RESET"
                        shift 2; continue
                    fi
                fi
                printf ' %s[%s]%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            ciano)
                [[ $colour != "$VMT_WARN" || -z $VMT_WARN ]] && colour=$VMT_B$VMT_TEXT
                printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            classico) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
            *) printf ' %s%2s.%s %s%s%s\n' "$VMT_A" "$n" "$VMT_RESET" "$colour" "$label" "$VMT_RESET";;
        esac
    done
}

vmt_prompt() {
    if [[ ${VMT_FRAME_WIDTH:-0} -gt 0 ]]; then
        vmt_box_prompt
        return 0
    fi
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
    local opt selected default VMT_SUBMENU=1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local title
    while true; do
        [[ ! -t 1 ]] || clear
        vmt_init
        title=$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')
        vmt_submenu_open
        vmt_submenu_title "$title"
        vmt_submenu_info "$(vmt_lang 'TEMA ATUAL' 'TEMA ACTUAL' 'CURRENT THEME'): $(vmt_theme_name "$VMT_THEME")"
        default=$(vmt_lang 'PADRÃO' 'PREDETERMINADO' 'DEFAULT')
        vmt_group "$(vmt_lang 'ESCOLHER TEMA' 'ELEGIR TEMA' 'CHOOSE THEME')" \
            1 "$(vmt_theme_name ciano) ($default)" 2 "$(vmt_theme_name grade)" 3 "$(vmt_theme_name classico)" \
            0 "$(vmt_lang 'VOLTAR' 'VOLVER' 'BACK')"
        vmt_prompt
        IFS= read -r opt || return 0
        vmt_after_box_input
        vmt_normalize_choice opt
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
        badvpn-7100.service badvpn-7200.service badvpn-7300.service badvpn-turbo-7100.service badvpn-turbo-7200.service badvpn-turbo-7300.service dropbear.service stunnel4.service
        lxproto.service slowdns.service vps-slowdns.service vps-manager-slowdns.service lxproto-slowdns.service
        fast-dns.service vps-fast-dns.service masterdns.service
        vps-manager-vaydns.service vps-manager-slipstream.service vps-manager-soar.service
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
    if [[ ${VMT_ONLY_ACTIVE:-0} == 1 ]]; then
        [[ $VMT_RESULT == ON ]] || return 0
        VMT_SHOWN=$((VMT_SHOWN+1))
        [[ $VMT_PORTS != *'*'* ]] || VMT_LOCAL_PORT=1
        [[ $VMT_PORTS != '?' ]] || VMT_UNKNOWN_PORT=1
    fi
    colour=$VMT_D
    [[ $VMT_RESULT != ON ]] || colour=$VMT_OK
    if [[ $VMT_THEME == ciano && ${VMT_SCREEN:-} == protocolos ]] &&
        (( VMT_COLS >= 36 || ${VMT_EMBED_STATUS:-0} == 1 )); then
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
    (( width >= 16 )) || width=16
    (( width <= 22 )) || width=22
    printf '%s' "$width"
}

vmt_connections() {
    local title legend='' VMT_ONLY_ACTIVE=1 VMT_SHOWN=0 VMT_LOCAL_PORT=0 VMT_UNKNOWN_PORT=0
    title=$(vmt_lang 'STATUS DAS CONEXÕES' 'ESTADO DE CONEXIONES' 'CONNECTION STATUS')
    if [[ $VMT_THEME == ciano ]] && (( VMT_COLS >= 36 || ${VMT_EMBED_STATUS:-0} == 1 )); then
        local left column
        column=$(vmt_status_width)
        [[ ${VMT_EMBED_STATUS:-0} == 1 ]] || vmt_rule
        if (( ${VMT_EMBED_STATUS:-0} == 1 && VMT_COLS < 34 )); then
            printf ' %s%s%s\n' "$VMT_A" "$title" "$VMT_RESET"
        else
            if (( ${#title} <= column )); then left=$title; else
                printf ' %s%s%s\n' "$VMT_A" "$title" "$VMT_RESET"
                left=$(vmt_lang 'PROTOCOLO' 'PROTOCOLO' 'PROTOCOL')
            fi
            printf ' %s%s%*s%s %s%-6s %s%s\n' "$VMT_A" "$left" "$((column - ${#left}))" '' "$VMT_RESET" "$VMT_D" \
                "$(vmt_lang 'ESTADO' 'ESTADO' 'STATE')" "$(vmt_lang 'PORTA' 'PUERTO' 'PORT')" "$VMT_RESET"
        fi
        [[ ${VMT_EMBED_STATUS:-0} == 1 ]] || vmt_rule
    else
        vmt_heading "$title"
    fi
    vmt_services
    if (( VMT_SHOWN == 0 )); then
        printf ' %s%s%s\n' "$VMT_D" "$(vmt_lang 'Nenhuma conexão ativa.' 'No hay conexiones activas.' 'No active connections.')" "$VMT_RESET"
        return 0
    fi
    if (( VMT_LOCAL_PORT )); then
        legend=$(vmt_lang '* só local' '* solo local' '* loopback only')
    fi
    if (( VMT_UNKNOWN_PORT )); then
        local unknown
        unknown=$(vmt_lang '? porta não confirmada' '? puerto sin confirmar' '? unconfirmed port')
        if [[ -n $legend ]] && (( ${#legend}+${#unknown}+4 > VMT_COLS )); then
            printf ' %s%s%s\n' "$VMT_D" "$legend" "$VMT_RESET"
            legend=$unknown
        else
            legend="${legend:+$legend · }$unknown"
        fi
    fi
    if [[ -n $legend ]]; then printf ' %s%s%s\n' "$VMT_D" "$legend" "$VMT_RESET"; fi
}

vmt_services() {
    vmt_service 'SSH' ssh.service sshd.service ssh.socket
    vmt_service 'BHTTP' bhttp.service bhttp-dtunnel.service superflash-bhttp.service turboproxy.service vps-btun-ssh-bhttp.service
    vmt_service 'BHTTP V2 NATIVO' btun-bhttp2.service
    vmt_service 'HCR 1.0' hcr.service
    vmt_service 'HCR 2.0' hcr-server.service
    vmt_service 'HCR FORJADO' hcr-turbo.service
    vmt_service 'HCR GAMER' hcr-gamer.service
    vmt_service 'SSH XHTTP (BTUN)' vps-btun-ssh-xhttp.service
    vmt_service 'XRAY' xray.service
    vmt_service 'TURBO MULTIPROXY' turbo-multiproxy.service
    vmt_service 'BTUN COMPLETO' vps-btun-core.service vps-btun-dt-bhttp.service vps-btun-dt-xhttp.service
    vmt_service 'WSPROXY' wsproxy.service
    vmt_service 'BADVPN' badvpn-7100.service badvpn-7200.service badvpn-7300.service badvpn-turbo-7100.service badvpn-turbo-7200.service badvpn-turbo-7300.service
    vmt_service 'LXPROTO' lxproto.service
    vmt_service 'SLOWDNS' slowdns.service vps-slowdns.service vps-manager-slowdns.service lxproto-slowdns.service
    vmt_service 'FAST DNS' fast-dns.service vps-fast-dns.service
    vmt_service 'MASTERDNS' masterdns.service
    vmt_service 'TUNEIS DNS' vps-manager-vaydns.service vps-manager-slipstream.service vps-manager-soar.service
}

vmt_clean_label() {
    local s=$1
    s=${s//$'\e[1m'/}; s=${s//$'\e[22m'/}
    printf '%s' "$s"
}

# O quadro usa colunas reais do terminal, sem contar sequências ANSI.
vmt_box_line() {
    local row=$1 plain=$1 sgr=$'\e\[[0-9;]*m' fill=$((VMT_FRAME_WIDTH-4))
    while [[ $plain =~ $sgr ]]; do plain=${plain/"${BASH_REMATCH[0]}"/}; done
    if (( ${#plain} > fill )); then
        # Mantenha a borda alinhada mesmo se a linha exceder a largura.
        row="${plain:0:fill-1}…"
        plain=$row
    fi
    printf '%s┃%s %s%s%*s %s┃%s\n' "$VMT_A" "$VMT_RESET" "$row" "$VMT_RESET" \
        "$((fill-${#plain}))" '' "$VMT_A" "$VMT_RESET"
}

vmt_box_border() {
    local fill
    printf -v fill '%*s' "$((VMT_FRAME_WIDTH-2))" ''
    printf '%s%s%s%s%s\n' "$VMT_A" "$1" "${fill// /━}" "$2" "$VMT_RESET"
}

vmt_box_prompt() {
    local prompt
    if (( VMT_FRAME_WIDTH >= 55 )); then
        prompt=$(vmt_lang 'Digite a opção e pressione Enter' 'Escriba la opción y pulse Enter' 'Enter an option and press Enter')
    else
        prompt=$(vmt_lang 'Digite a opção:' 'Escriba la opción:' 'Enter an option:')
    fi
    vmt_box_border ┣ ┫
    vmt_box_line "${VMT_A}VPS ›$VMT_RESET  $VMT_D$prompt"
    vmt_box_border ┗ ┛
    VMT_FRAME_CURSOR=0
    if [[ -t 0 && -t 1 && ${TERM:-dumb} != dumb ]]; then
        # Volte ao campo de entrada após desenhar a borda inferior.
        printf '\e[2A\e[%dG' "$((${#prompt}+11))"
        VMT_FRAME_CURSOR=1
    fi
}

vmt_after_box_input() {
    if [[ ${VMT_FRAME_CURSOR:-0} == 1 ]]; then printf '\n'; fi
    VMT_FRAME_CURSOR=0
}

# A numeração deste renderizador é exclusiva do menu principal.
vmt_main_marker() {
    # Padrao de todos os menus: numero azul ciano, colchetes amarelos.
    local destination=$1 number=$2 yellow=$3 digits=$'\e[1;96m'
    [[ -z $VMT_WARN ]] || digits=$'\e[1;96m'
    printf -v "$destination" '%s[%s%02d%s]%s' "$yellow" "$digits" "$number" "$yellow" "$VMT_RESET"
}

vmt_main_options() {
    local number marker label right_marker right_label gap yellow= label_style
    [[ -z $VMT_WARN ]] || yellow=$'\e[1;93m'
    while (( $# >= 2 )); do
        number=$1 label=$2
        shift 2
        vmt_main_marker marker "$number" "$yellow"
        label_style=$VMT_B
        if (( VMT_FRAME_WIDTH > 0 )); then label_style+=$VMT_TEXT; fi
        if [[ $number == 99 && -n $VMT_WARN ]]; then label_style=$VMT_WARN; fi
        if (( VMT_FRAME_WIDTH > 0 )); then
            vmt_submenu_row "$label" "$marker . " "$label_style"
        elif [[ $VMT_THEME == grade ]] && (( $# >= 2 )) && (( VMT_COLS >= 81 && ${#label} <= 31 && ${#2} <= 31 )) &&
             [[ $number != 99 && $1 != 99 ]]; then
            vmt_main_marker right_marker "$1" "$yellow"
            right_label=$2
            gap=$((31 - ${#label}))
            printf ' %s . %s%s%s%*s │ %s . %s%s%s\n' \
                "$marker" "$VMT_B" "$label" "$VMT_RESET" "$gap" '' \
                "$right_marker" "$VMT_B" "$right_label" "$VMT_RESET"
            shift 2
        else
            printf ' %s . %s%s%s\n' "$marker" "$label_style" "$label" "$VMT_RESET"
        fi
    done
}


# Abre uma moldura única para menus Ciano; os outros temas mantêm seu visual.
vmt_submenu_open() {
    VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]] || return 0
    VMT_FRAME_WIDTH=$((VMT_COLS-1))
    (( VMT_FRAME_WIDTH <= 68 )) || VMT_FRAME_WIDTH=68
    vmt_box_border ┏ ┓
}

# Uma linha que não cabe é continuada, não cortada. wc -L mede a largura
# das linhas antigas com ícones (que podem ocupar duas colunas).
vmt_submenu_row() {
    local LC_ALL=C.UTF-8 label=$1 prefix=${2:-} style=${3:-$VMT_B$VMT_TEXT}
    local fill=$((VMT_FRAME_WIDTH-4)) base indent chunk measure span continuation
    base=$(vmt_plain "$prefix")
    indent=${#base}
    printf -v continuation '%*s' "$indent" ''
    while :; do
        span=$((fill-indent))
        chunk=${label:0:span}
        measure=$(printf '%s' "$chunk" | wc -L)
        while (( measure > span )); do
            chunk=${chunk%?}
            measure=$(printf '%s' "$chunk" | wc -L)
        done
        printf '%s┃%s %s%s%s%s%*s %s┃%s\n' "$VMT_A" "$VMT_RESET" "$prefix" "$style" "$chunk" "$VMT_RESET" \
            "$((span-measure))" '' "$VMT_A" "$VMT_RESET"
        label=${label:${#chunk}}
        [[ -n $label ]] || break
        label=${label# }
        [[ -n $label ]] || break
        prefix=$continuation
    done
}

vmt_sem_emoji() {
    printf '%s' "$1" | perl -CS -pe 's/[\x{1F000}-\x{1FAFF}\x{2300}-\x{23FF}\x{25A0}-\x{25FF}\x{2600}-\x{27BF}\x{2B00}-\x{2BFF}\x{FE0F}]//g'
}

vmt_plain() {
    local s=$1 sgr=$'\e\[[0-9;]*[mHJ]'
    while [[ $s =~ $sgr ]]; do s=${s/"${BASH_REMATCH[0]}"/}; done
    # Não reaplique controles do terminal vindos de valores exibidos.
    s=${s//[[:cntrl:]]/}
    s=$(vmt_sem_emoji "$s")
    printf '%s' "$s"
}

vmt_submenu_choice() {
    local num=$1 label=$(vmt_sem_emoji "${2^^}") style=${3:-$VMT_B$VMT_TEXT} num_mark yellow=
    if [[ ${VMT_PROTOCOL_SCREEN:-0} == 1 ]]; then
        [[ -z $VMT_WARN ]] || yellow=$'\e[1;93m'
        vmt_main_marker num_mark "$((10#$num))" "$yellow"
    else
        printf -v num_mark '%s[%02d]%s' "$VMT_A" "$((10#$num))" "$VMT_RESET"
    fi
    if (( VMT_FRAME_WIDTH > 0 )); then
        vmt_submenu_row "$label" "$num_mark . " "$style"
    else
        printf ' %s . %s%s%s\n' "$num_mark" "$style" "$label" "$VMT_RESET"
    fi
}

# Adaptador apenas para a saída de apresentação dos módulos antigos.
# O prompt e o case continuam no shell original, fora deste renderizador.
vmt_legacy_screen() {
    local VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0 row plain opts='^(\[([0-9]{1,2})\]|([0-9]{1,2})(\.| +➔))[[:blank:]]*(.*)$'
    local bar='^[─━═├┤┣┫╠╣=-]{3,}$' boundary='^[│┃║]|[│┃║]$' label num style pending=0 rendered=0 opcoes=0
    if [[ ${VMT_PROTOCOL_SCREEN:-0} != 1 ]] &&
       { [[ $VMT_THEME != ciano && ${1:-} != --frame ]] || (( VMT_COLS < 32 )); }; then
        cat
        return
    fi
    vmt_submenu_open
    while IFS= read -r row; do
        plain=$(vmt_plain "$row")
        plain=${plain#"${plain%%[! ]*}"}
        plain=${plain%"${plain##*[! ]}"}
        case "$plain" in
            ''|[╔╚╭╰┏┗]*[╗╝╮╯┓┛]) continue ;;
        esac
        if [[ $plain =~ $bar ]]; then (( rendered > 1 )) && pending=1; continue; fi
        while [[ $plain =~ $boundary ]]; do
            plain=${plain#${BASH_REMATCH[0]}}
            plain=${plain%${BASH_REMATCH[0]}}
            plain=${plain#"${plain%%[! ]*}"}
            plain=${plain%"${plain##*[! ]}"}
        done
        if (( pending )); then
            if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; else vmt_rule; fi
            pending=0
        fi
        style=$VMT_B$VMT_TEXT
        if [[ $row == *$'\e[1;31m'* || $row == *$'\e[1;91m'* ]]; then style=$VMT_WARN
        elif (( ! rendered )); then style=$VMT_A; fi
        if (( ! rendered )) && (( VMT_FRAME_WIDTH > 0 )) && [[ ! $plain =~ $opts ]]; then
            # Primeira linha de qualquer submenu legado: titulo padrao.
            vmt_box_line "$(vmt_title_bar "$plain" "$((VMT_FRAME_WIDTH-4))")"
            vmt_box_border ┣ ┫
        elif [[ $plain =~ $opts ]]; then
            if (( ! opcoes && rendered > 1 && VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
            opcoes=1
            num=${BASH_REMATCH[2]:-${BASH_REMATCH[3]}} label=${BASH_REMATCH[5]}
            case ${label^^} in
                *DESINSTALAR*|*ELIMINAR*|*REMOVER*|*UNINSTALL*|*DELETE*) style=$VMT_WARN ;;
            esac
            vmt_submenu_choice "$num" "$label" "$style"
        else
            if (( VMT_FRAME_WIDTH > 0 )); then vmt_submenu_row "$plain" '' "$style"
            else printf ' %s%s%s\n' "$style" "$plain" "$VMT_RESET"; fi
        fi
        rendered=$((rendered+1))
    done
    if (( VMT_FRAME_WIDTH > 0 )) && [[ ${1:-} != --prompt ]]; then vmt_box_border ┗ ┛; fi
}

# Não capture stdin do usuário. As funções de desenho escrevem num descritor
# separado; a leitura continua usando o terminal original.
vmt_draw_legacy() {
    local VMT_THEME VMT_COLS VMT_A VMT_B VMT_D VMT_OK VMT_WARN VMT_RESET VMT_TEXT VMT_LINE
    vmt_init
    vmt_legacy_screen "$@"
}

# Prompt padrao dentro da moldura para submenus legados.
vmt_prompt_read() {
    local __var=$1 __valor
    if [[ $VMT_THEME == ciano ]] && (( VMT_COLS >= 32 )); then
        VMT_FRAME_WIDTH=$((VMT_COLS-1)); (( VMT_FRAME_WIDTH <= 68 )) || VMT_FRAME_WIDTH=68
        vmt_box_prompt
        IFS= read -r __valor || return 1
    else
        read -rp "Opção: " __valor || return 1
    fi
    printf -v "$__var" '%s' "$__valor"
}

vmt_normalize_choice() {
    local -n selection=$1
    [[ ${selection:-} != 0[0-9] ]] || selection=${selection#0}
}

vmt_main_ciano() {
    local overview online cpu stats uptime names
    # Deixe margem à direita no celular, mas aproveite terminais estreitos.
    VMT_FRAME_WIDTH=$((VMT_COLS-8))
    (( VMT_FRAME_WIDTH >= 31 )) || VMT_FRAME_WIDTH=31
    (( VMT_FRAME_WIDTH <= 62 )) || VMT_FRAME_WIDTH=62

    cpu="CPU $CPU_PER%"
    online="$(vmt_lang 'USUÁRIOS ONLINE' 'USUARIOS EN LÍNEA' 'USERS ONLINE'): $CONECTADOS"
    uptime=$(awk '{n=int($1/3600); printf "%dd %02dh",int(n/24),n%24}' /proc/uptime 2>/dev/null) || :
    stats="RAM $RAM_PER% · $(vmt_lang 'DISCO' 'DISCO' 'DISK') $DISK_PER"
    vmt_box_border ┏ ┓
    # Topo: nome centralizado, azul, com fundo branco em toda a largura.
    local bar='SCRIPT VPS-MANAGER' largura=$((VMT_FRAME_WIDTH-4)) esq dir
    esq=$(( (largura-${#bar}) / 2 )); dir=$(( largura-${#bar}-esq ))
    local bar_cor=$'\e[1;34;47m'$(printf '%*s%s%*s' "$esq" '' "$bar" "$dir" '')$'\e[0m'
    vmt_box_line "$bar_cor"
    vmt_box_border ┣ ┫
    vmt_box_line "${VMT_A}VPS-MANAGER"
    overview=$(vmt_lang 'VISÃO GERAL' 'RESUMEN' 'OVERVIEW')
    vmt_box_line "$VMT_D$overview"
    if (( ${#cpu}+${#online}+3 <= VMT_FRAME_WIDTH-4 )); then
        vmt_box_line "$VMT_B$VMT_TEXT$cpu   $online"
    else
        vmt_box_line "$VMT_B$VMT_TEXT$cpu"
        vmt_box_line "$VMT_B$VMT_TEXT$online"
    fi
    if (( ${#stats}+${#uptime}+3 <= VMT_FRAME_WIDTH-4 )); then
        vmt_box_line "$VMT_D$stats${uptime:+ · $uptime}"
    else
        vmt_box_line "$VMT_D$stats"
        [[ -z $uptime ]] || vmt_box_line "$VMT_D$(vmt_lang 'ATIVO HÁ' 'ACTIVO DESDE' 'UPTIME'): $uptime"
    fi
    if [[ -n $SSH_ONLINE_ROWS ]]; then
        while IFS= read -r names; do
            vmt_box_line "${names# }"
        done < <(vps_ssh_online_summary "$SSH_ONLINE_ROWS")
    fi

    vmt_box_border ┣ ┫
    vmt_box_line "$VMT_A$(vmt_lang 'MENU PRINCIPAL' 'MENÚ PRINCIPAL' 'MAIN MENU')"
    vmt_main_options \
        1 "$(vmt_lang 'GESTÃO DE USUÁRIO SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')" \
        2 "$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')" \
        3 "$(vmt_lang 'CONFIGURAR BANNER HTML' 'CONFIGURAR BANNER HTML' 'CONFIGURE HTML BANNER')" \
        4 "$(vmt_lang 'MONITOR DE PORTAS' 'MONITOR DE PUERTOS' 'PORT MONITOR')" \
        5 "$(vmt_lang 'GERENCIAR PAINEL WEB' 'GESTIONAR PANEL WEB' 'MANAGE WEB PANEL')" \
        6 "$(vmt_lang 'ATUALIZAR SCRIPT' 'ACTUALIZAR SCRIPT' 'UPDATE SCRIPT')" \
        7 "$(vmt_lang 'INSTALAR CHECKUSER' 'INSTALAR CHECKUSER' 'INSTALL CHECKUSER')" \
        8 "$(vmt_lang 'FERRAMENTAS E SISTEMA' 'HERRAMIENTAS Y SISTEMA' 'TOOLS & SYSTEM')" \
        9 "$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')" \
        10 "CHECKUSER LUMEX" \
        11 "$(vmt_lang 'BOT OFICIAL DO TELEGRAM' 'BOT OFICIAL DE TELEGRAM' 'OFFICIAL TELEGRAM BOT')" \
        99 "$(vmt_lang 'DESINSTALAR SCRIPT' 'DESINSTALAR SCRIPT' 'UNINSTALL SCRIPT')" \
        0 "$(vmt_lang 'SAIR' 'SALIR' 'EXIT')"
}

vmt_main_view() {
    local VMT_SCREEN=main show2
    vmt_init
    VMT_FRAME_WIDTH=0
    if [[ $VMT_THEME == ciano && $VMT_COLS -ge 32 ]]; then
        vmt_main_ciano
        return
    fi
    vmt_header "$(vmt_lang 'MENU PRINCIPAL' 'MENÚ PRINCIPAL' 'MAIN MENU')"
    vmt_heading "$(vmt_lang 'VISÃO GERAL' 'RESUMEN' 'OVERVIEW')"
    printf ' CPU %s%%  |  RAM %s%%  |  %s %s\n' "$CPU_PER" "$RAM_PER" "$(vmt_lang 'DISCO' 'DISCO' 'DISK')" "$DISK_PER"
    printf ' %s: %s  |  %s: %s\n' "$(vmt_clean_label "$M_CREATED")" "$USERS_CREADOS" "$(vmt_clean_label "$M_ACT")" "$CONECTADOS"
    vps_ssh_online_summary "$SSH_ONLINE_ROWS"
    printf ' %s: %s\n %s: %s\n %s: %s\n' "$(vmt_clean_label "$M_OS")" "$OS" "$M_IP" "$IP" "$(vmt_clean_label "$M_DOM")" "$(vmt_clean_label "$SUBDOMINIO")"
    show2=$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')
    vmt_group "$(vmt_lang 'ACESSO E PROTOCOLOS' 'ACCESO Y PROTOCOLOS' 'ACCESS & PROTOCOLS')" \
        1 "$(vmt_lang 'GESTÃO DE USUÁRIO SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')" 2 "$show2" \
        3 "$(vmt_clean_label "$M_OPT3")" 4 "$(vmt_clean_label "$M_OPT4")" 7 "$(vmt_clean_label "$M_OPT7")" \
        10 "CHECKUSER LUMEX" \
        11 "$(vmt_lang 'BOT OFICIAL DO TELEGRAM' 'BOT OFICIAL DE TELEGRAM' 'OFFICIAL TELEGRAM BOT')"
    vmt_group "$(vmt_lang 'MANUTENÇÃO' 'MANTENIMIENTO' 'MAINTENANCE')" \
        5 "$(vmt_clean_label "$M_OPT5")" 6 "$(vmt_clean_label "$M_OPT6")" 8 "$(vmt_clean_label "$M_OPT8")" \
        9 "$(vmt_lang 'TEMAS MANAGER' 'TEMAS MANAGER' 'MANAGER THEMES')"
    vmt_group "$(vmt_lang 'SAÍDA' 'SALIDA' 'EXIT')" \
        99 "$(vmt_clean_label "$M_OPT99")" 0 "$(vmt_clean_label "$M_OPT0")"
}

vmt_submenu_title() {
    if (( VMT_FRAME_WIDTH > 0 )); then
        vmt_box_line "$(vmt_title_bar "$1" "$((VMT_FRAME_WIDTH-4))")"
        vmt_box_border ┣ ┫
    else
        vmt_header "$1"
    fi
}

vmt_submenu_info() {
    if (( VMT_FRAME_WIDTH > 0 )); then vmt_submenu_row "$1" '' "$VMT_D"
    else printf ' %s\n' "$1"; fi
}

vmt_ssh_view() {
    local VMT_SCREEN=ssh VMT_SUBMENU=1 rows count='?' created
    vmt_init
    vmt_submenu_open
    vmt_submenu_title "$(vmt_lang 'GESTÃO DE USUÁRIOS SSH' 'GESTIÓN DE USUARIOS SSH' 'SSH USER MANAGEMENT')"
    created=$(awk -F: '$3 >= 1000 && $1 != "nobody" {n++} END {print n+0}' /etc/passwd)
    if rows=$(vps_ssh_online_rows); then count=$(awk 'NF {n++} END {print n+0}' <<< "$rows"); fi
    vmt_submenu_info "$(vmt_lang 'CADASTRADOS' 'REGISTRADOS' 'REGISTERED'): $created  |  $(vmt_lang 'ONLINE' 'EN LÍNEA' 'ONLINE'): $count"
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

# O cache versionado também entrega submenus executados em outro shell. O
# caminho lógico mantém o diretório dos arquivos do protocolo já instalado.
vmt_run_program() {
    local program=$1 script theme ui=''
    shift
    script=${VMT_PROGRAMS[$program]:-}
    theme=${VMT_PROGRAMS[menu_theme.sh]:-}
    case "$program" in
        dtunnel/menu.sh|turbo-multiproxy/menu.sh) ui=${VMT_PROGRAMS[bhttp_menu_ui.sh]:-} ;;
    esac
    [[ -f $script && -f $theme ]] || return 1
    bash -c '
        source "$1" || exit 1
        if [[ -n $2 ]]; then source "$2" || exit 1; fi
        program=$3
        shift 3
        source "$program" "$@"
    ' "/etc/vps-manager/core/$program" "$theme" "$ui" "$script" "$@"
}
