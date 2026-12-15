#!/bin/bash
# Relatório local: uma linha por login efetivo, seguida de suas sessões.
vps_ssh_online_rows() (
    set -o pipefail
    export LC_ALL=C
    ps -ww -eo euid=,euser:256=,stat=,comm=,args= |
        awk '
            $1 !~ /^[0-9]+$/ || $1 == 0 || $2 !~ /^[a-zA-Z_][a-zA-Z0-9_.-]*[$]?$/ || $3 ~ /^[ZX]/ { next }
            $4 == "dropbear" { sessions[$2]++; next }
            ($4 == "sshd" || $4 == "sshd-session") &&
                ($5 == "sshd:" || $5 == "sshd-session:") &&
                index($6, $2 "@") == 1 { sessions[$2]++ }
            END { for (user in sessions) printf "%s\t%d\n", user, sessions[user] }
        ' | sort
)

vps_ssh_online_text() {
    local key=$1
    case "${SYS_LANG:-pt}:$key" in
        pt:empty) echo 'Nenhum usuário SSH online.' ;;
        en:empty) echo 'No SSH users online.' ;;
        *:empty) echo 'Ningún usuario SSH en línea.' ;;
        pt:error) echo 'Não foi possível consultar as sessões SSH.' ;;
        en:error) echo 'Could not list SSH sessions.' ;;
        *:error) echo 'No se pudieron consultar las sesiones SSH.' ;;
        pt:more) echo 'Lista completa: Gestão de usuários → 5' ;;
        en:more) echo 'Full list: SSH users → 5' ;;
        *:more) echo 'Lista completa: Gestión de usuarios → 5' ;;
    esac
}

vps_ssh_online_summary() {
    local rows=$1 user count shown=0
    [[ -n "$rows" ]] || return 0
    while IFS=$'\t' read -r user count; do
        if ((shown == 3)); then
            printf '  %s\n' "$(vps_ssh_online_text more)"
            break
        fi
        printf '  👤 %.32s · %s SSH\n' "$user" "$count"
        shown=$((shown+1))
    done <<< "$rows"
}

vps_ssh_online_menu() {
    local rows user count
    clear
    $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
        echo -e "${C_YELLOW:-}      ${T[VERIFICAR CONEXIONES EN VIVO]:-VERIFICAR CONEXIONES EN VIVO}      ${C_RST:-}"
        if ! rows=$(vps_ssh_online_rows); then
            vps_ssh_online_text error
        elif [[ -z "$rows" ]]; then
            vps_ssh_online_text empty
        else
            while IFS=$'\t' read -r user count; do
                printf ' 👤 %s → %s %s\n' "$user" "$count" "${TP[conexión(es)]:-sesión(es) SSH}"
            done <<< "$rows"
        fi
    )
    read -r -p 'Enter...' || :
}
