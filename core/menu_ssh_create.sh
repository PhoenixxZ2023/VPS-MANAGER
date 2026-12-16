#!/usr/bin/env bash
# Display only listeners running now. A local target on an actual sshd port
# is required for relay rows; Xray XHTTP is not the same protocol as SSH XHTTP.
vps_ssh_active_rows() {
    local sockets ssh_ports svc label exec_line target pid
    local target_re='(^|[[:space:]])--?target(=|[[:space:]])(127\.0\.0\.1|localhost|\[::1\]):([0-9]{1,5})([[:space:];}]|$)'
    local sshport_re='(^|[[:space:]])--ssh-port(=|[[:space:]])([0-9]{1,5})([[:space:];}]|$)'
    sockets=$(ss -H -ltnp 2>/dev/null) || return 1
    ssh_ports=$(awk '
        index($0,"\"sshd\",") && $4 ~ /^(127\.[^:]*|\[::1\]|0\.0\.0\.0|\[::\]|\*):/ {
            p=$4; sub(/.*:/,"",p); if(p ~ /^[0-9]+$/) print p
        }' <<< "$sockets" | sort -un)
    for svc in ssh.service sshd.service; do
        pid=$(systemctl show -p MainPID --value "$svc" 2>/dev/null) || continue
        if [[ $pid =~ ^[1-9][0-9]*$ ]]; then
            vps_ssh_socket_rows "$sockets" "$pid" 'SSH direto'
            break
        fi
    done
    while IFS='|' read -r svc label; do
        systemctl is-active --quiet "$svc" || continue
        exec_line=$(systemctl show -p ExecStart --value "$svc" 2>/dev/null) || continue
        if [[ $exec_line =~ $target_re ]]; then
            target=${BASH_REMATCH[4]}
        elif [[ $svc == bhttp-dtunnel.service && $exec_line =~ $sshport_re ]]; then
            target=${BASH_REMATCH[3]}
        else
            continue
        fi
        grep -Fxq -- "$target" <<< "$ssh_ports" || continue
        pid=$(systemctl show -p MainPID --value "$svc" 2>/dev/null) || continue
        [[ $pid =~ ^[1-9][0-9]*$ ]] || continue
        vps_ssh_socket_rows "$sockets" "$pid" "$label"
    done <<'SERVICES'
hcr-server.service|HCR 2.0
hcr.service|HCR 1.0
hcr-turbo.service|HCR Forjado
hcr-gamer.service|HCR Gamer
btun-bhttp2.service|SSH BHTTP v2
bhttp-dtunnel.service|BHTTP DTunnel
vps-btun-ssh-bhttp.service|SSH BHTTP (BTUN Completo)
vps-btun-ssh-xhttp.service|SSH XHTTP (BTUN Completo · TLS)
SERVICES
}

vps_ssh_socket_rows() {
    awk -v pid="$2" -v label="$3" '
        index($0,",pid=" pid ",") {
            listen=$4; port=listen; sub(/.*:/,"",port)
            if(port !~ /^[0-9]+$/) next
            type=listen ~ /^(127\.|\[::1\]:)/ ? "local" : "interface de rede"
            if (!seen[port,type]++) printf "  🟢 %s · TCP %s (%s)\n",label,port,type
        }' <<< "$1"
}

vps_ssh_api() {
    # The password reaches the privileged helper over stdin, not argv.
    printf '%s\n' "$@" |
        python3 -c 'import json,sys; print(json.dumps(sys.stdin.read().split("\n")[:-1]))' |
        /etc/vps-manager/core/xray/provision
}

# Só aceita um login literal; nunca gera um Match sem usuário nem com padrões.
vps_ssh_banner_login_ok() {
    local LC_ALL=C
    [[ ${1:-} =~ ^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}$ ]]
}

# Caminhos passados explicitamente para o teste; produção usa os padrões.
vps_ssh_banner_change() (
    local action=$1 name=${2:-} expiry=${3:-} days=${4:-} limit=${5:-}
    local cfg=${6:-/etc/ssh/sshd_config} dir=${7:-/etc/vps-manager} base=${8:-/etc/issue.net}
    local banner backup='' staged='' body='' fd
    vps_ssh_banner_login_ok "$name" || return 1
    case $action in
        set) [[ $expiry =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ &&
                $days =~ ^[0-9]{1,5}$ && $limit =~ ^[1-9][0-9]{0,4}$ ]] || return 1 ;;
        remove) ;;
        *) return 1 ;;
    esac
    banner="$dir/banner_${name}.net"
    [[ -f $cfg && ! -L $cfg ]] || return 1
    umask 077
    exec {fd}>"$dir/.ssh-banner.lock" || return 1
    flock -w 5 "$fd" || return 1
    sshd -t -f "$cfg" || return 1
    trap 'rm -f -- "$backup" "$staged" "$body"' EXIT
    backup=$(mktemp "${cfg%/*}/.menussh-backup.XXXXXXXX") || return 1
    staged=$(mktemp "${cfg%/*}/.menussh-banner.XXXXXXXX") || return 1
    cp -p -- "$cfg" "$backup" && cp -p -- "$backup" "$staged" || return 1
    awk -v action="$action" -v match_line="Match User $name" -v banner="Banner $banner" '
        function trimmed(s) { sub(/^[[:blank:]]+/, "", s); sub(/[[:blank:]]+$/, "", s); return s }
        { lines[NR]=$0 }
        END {
            for (i=1; i<=NR; i++) {
                if (trimmed(lines[i])==match_line && trimmed(lines[i+1])==banner) {
                    found=1
                    if (action=="remove") {
                        # Mantenha a condição se houver outras regras no mesmo Match.
                        for (j=i+2; j<=NR && lines[j] ~ /^[[:blank:]]*(#.*)?$/; j++) {}
                        if (j<=NR && tolower(trimmed(lines[j])) !~ /^match[[:blank:]]/) print lines[i]
                        i++
                        continue
                    }
                }
                print lines[i]
            }
            if (!found && action=="set") { print ""; print match_line; print banner }
        }' "$backup" > "$staged" || return 1
    sshd -t -f "$staged" && cmp -s "$cfg" "$backup" || return 1
    if [[ $action == set ]]; then
        body=$(mktemp "$dir/.banner.XXXXXXXX") || return 1
        {
            if [[ -r $base ]]; then cat -- "$base" || return 1; fi
            printf '<br><font color="cyan">=======================</font><br>\n'
            printf '<font color="yellow">👤 Usuario:</font> <font color="white">%s</font><br>\n' "$name"
            printf '<font color="yellow">📅 Expira:</font> <font color="white">%s (%s Días)</font><br>\n' "$expiry" "$days"
            printf '<font color="yellow">🔒 Límite:</font> <font color="white">%s Conexiones</font><br>\n' "$limit"
        } > "$body" || return 1
        chmod 0644 "$body" && mv -fT -- "$body" "$banner" || return 1
    fi
    if ! cmp -s "$backup" "$staged"; then
        mv -fT -- "$staged" "$cfg" || return 1
        if ! { systemctl reload ssh.service || systemctl reload sshd.service; }; then
            mv -fT -- "$backup" "$cfg"
            return 1
        fi
    fi
    if [[ $action == remove ]]; then rm -f -- "$banner" || return 1; fi
)

vps_ssh_create_banner() {
    vps_ssh_banner_change set "$@" >/dev/null 2>&1
}

# Formulários usam a paleta do tema, sem moldura enquanto se digita.
vps_ssh_form_start() {
    [[ ! -t 1 ]] || clear
    if declare -F vmt_init >/dev/null; then vmt_init; fi
    printf '\n%sVPS-MANAGER  /  GESTÃO DE USUÁRIOS SSH%s\n' "${VMT_D:-}" "${VMT_RESET:-}"
    printf '%s%s%s\n\n' "${VMT_A:-}" "$1" "${VMT_RESET:-}"
}

vps_ssh_notice() {
    local tone=$1 style=''
    [[ $tone != error ]] || style=${VMT_WARN:-}
    [[ $tone != ok ]] || style=${VMT_OK:-}
    printf '%s%s%s\n' "$style" "$2" "${VMT_RESET:-}"
}

vps_ssh_ask() {
    local -n field=$1
    printf '%s%s%s ' "${VMT_A:-}" "$2" "${VMT_RESET:-}"
    IFS= read -r field && [[ $field != 0 ]]
}

vps_ssh_pause() {
    local answer
    printf '\nPressione Enter para voltar...'
    IFS= read -r answer || :
}

vps_ssh_num() {
    local -n value=$1
    local label=$2 max=$3 candidate
    while vps_ssh_ask candidate "$label"; do
        if [[ $candidate =~ ^[1-9][0-9]{0,4}$ ]] && (( candidate <= max )); then
            value=$candidate
            return 0
        fi
        vps_ssh_notice error "Digite um número de 1 a $max e tente novamente."
    done
    return 1
}

vps_ssh_summary() {
    printf 'USUÁRIO SSH CRIADO\n'
    printf 'Usuário: %s\nVencimento: %s (%s dias)\nLimite SSH: %s conexões\n' \
        "$user" "$expiry" "$dias" "$limite"
    printf '────────────────────\n'
    printf 'CONEXÕES ATIVAS QUE USAM O SSH LOCAL\n'
    if [[ -n $rows ]]; then printf '%s\n' "$rows"; else echo 'Nenhuma escuta compatível confirmada.'; fi
    echo 'Escuta ativa não confirma acesso de fora da VPS.'
    if [[ -n $xray_info ]]; then printf '────────────────────\nXRAY · ACESSO SEPARADO (UUID)\n%s\n' "$xray_info"; fi
    if [[ -n $banner_notice ]]; then printf '%s\n' "$banner_notice"; fi
}

vps_ssh_create() (
    set +x
    local LC_ALL=C.UTF-8
    local user senha dias limite expiry result reply rows xray_info='' banner_notice=''
    vps_ssh_form_start 'CRIAR USUÁRIO SSH'
    printf '%sDigite 0 em qualquer campo para voltar.%s\n\n' "${VMT_D:-}" "${VMT_RESET:-}"
    while :; do
        vps_ssh_ask user '[1/4] Usuário:' || return 0
        if [[ ! $user =~ ^[a-z][a-z0-9]{4,11}$ ]]; then
            vps_ssh_notice error 'Usuário inválido. Use 5 a 12 letras minúsculas ou números e comece com uma letra. Digite novamente.'
        elif getent passwd "$user" >/dev/null || [[ -e /etc/vps-manager/limite_$user ]]; then
            vps_ssh_notice error 'Esse usuário já existe. Digite outro nome.'
        else
            break
        fi
    done
    while :; do
        vps_ssh_ask senha '[2/4] Senha (visível):' || return 0
        if [[ $senha =~ ^[[:alnum:][:punct:]]{5,12}$ && $senha != *:* ]]; then
            break
        fi
        vps_ssh_notice error 'Senha inválida. Use 5 a 12 letras, números ou símbolos, sem espaços nem dois-pontos (:). Digite novamente.'
    done
    vps_ssh_num dias '[3/4] Validade em dias:' 3650 || return 0
    vps_ssh_num limite '[4/4] Limite de conexões:' 65535 || return 0
    expiry=$(date -d "+$dias days" +%F) || return 1
    if ! result=$(vps_ssh_api ssh "$user" "$senha" "$dias" "$limite" 2>&1); then
        # Do not echo arbitrary helper output that could contain a password.
        vps_ssh_notice error 'Não foi possível criar a conta SSH. Nenhum resumo de sucesso foi gerado.'
        vps_ssh_pause
        return 1
    fi
    unset senha
    local actual
    actual=$(sed -nE 's/^Vencimento: ([0-9]{4}-[0-9]{2}-[0-9]{2})$/\1/p' <<< "$result" | head -n1)
    expiry=${actual:-$expiry}
    unset result
    if ! vps_ssh_create_banner "$user" "$expiry" "$dias" "$limite"; then
        banner_notice='O usuário foi criado, mas o banner não pôde ser aplicado. Confira o SSH.'
    fi
    if declare -F vps_lxcu_ready >/dev/null && vps_lxcu_ready &&
       ! vps_lxcu_sync sync "$user"; then
        banner_notice+=" A conta foi criada, mas ficou sem CheckUser; confira a política SSH e o arquivo de limite."
    fi
    if [[ $(vps_ssh_api active 2>/dev/null) == sim ]]; then
        IFS= read -r -p 'Criar também acesso Xray separado (UUID)? [s/N] ' reply || reply=
        if [[ $reply =~ ^[sS]([iI][mM])?$ ]]; then
            xray_info=$(vps_ssh_api xray "$user" "$dias" 2>&1) ||
                xray_info='O SSH foi criado, mas não foi possível criar o acesso Xray.'
        fi
    fi
    rows=$(vps_ssh_active_rows) || rows=''
    [[ ! -t 1 ]] || clear
    if declare -F vmt_draw_legacy >/dev/null; then
        vmt_draw_legacy --frame < <(vps_ssh_summary)
    else
        vps_ssh_summary
    fi
    vps_ssh_pause
)
