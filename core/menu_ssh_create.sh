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

vps_ssh_create_banner() (
    local cfg=/etc/ssh/sshd_config backup fd
    [[ -f $cfg && ! -L $cfg ]] && sshd -t >/dev/null 2>&1 || return 1
    umask 077
    exec {fd}>/etc/vps-manager/.ssh-banner.lock || return 1
    flock -w 5 "$fd" || return 1
    backup=$(mktemp /etc/ssh/.menussh-banner.XXXXXXXX) || return 1
    trap 'rm -f -- "$backup"' EXIT
    cp -p -- "$cfg" "$backup" || return 1
    if ! generar_banner_usuario "$@" >/dev/null 2>&1 || ! sshd -t >/dev/null 2>&1; then
        mv -fT -- "$backup" "$cfg"
        return 1
    fi
    if ! { systemctl reload ssh.service || systemctl reload sshd.service; } >/dev/null 2>&1; then
        mv -fT -- "$backup" "$cfg"
        return 1
    fi
)

vps_ssh_create() (
    set +x
    local user senha dias limite expiry result reply rows xray_info='' banner_notice=''
    command -v clear >/dev/null && clear
    printf '\n%s\n' '╭─ 👤 CRIAR USUÁRIO SSH ─────────────'
    IFS= read -r -p '👤 Usuário: ' user || return 1
    IFS= read -rs -p '🔑 Senha: ' senha || return 1; printf '\n'
    IFS= read -r -p '📅 Validade em dias: ' dias || return 1
    IFS= read -r -p '👥 Limite de conexões [1]: ' limite || return 1
    limite=${limite:-1}
    if [[ ! $user =~ ^[a-z][a-z0-9_-]{1,31}$ || ! $dias =~ ^[1-9][0-9]{0,3}$ || $dias -gt 3650 ||
          ! $limite =~ ^[1-9][0-9]{0,4}$ || $limite -gt 65535 || -z $senha ]]; then
        echo 'Confira o usuário, a senha, a validade e o limite.'
        IFS= read -r -p 'Enter para voltar...' reply
        return 1
    fi
    expiry=$(date -d "+$dias days" +%F) || return 1
    if ! result=$(vps_ssh_api ssh "$user" "$senha" "$dias" "$limite" 2>&1); then
        # Do not echo arbitrary helper output that could contain a password.
        echo 'Não foi possível criar a conta. Confira se o usuário já existe e se a senha é válida.'
        IFS= read -r -p 'Enter para voltar...' reply
        return 1
    fi
    local actual
    actual=$(sed -nE 's/^Vencimento: ([0-9]{4}-[0-9]{2}-[0-9]{2})$/\1/p' <<< "$result" | head -n1)
    expiry=${actual:-$expiry}
    unset result
    if ! vps_ssh_create_banner "$user" "$expiry" "$dias" "$limite"; then
        banner_notice='O usuário foi criado, mas o banner não pôde ser aplicado. Confira o SSH.'
    fi
    if [[ $(vps_ssh_api active 2>/dev/null) == sim ]]; then
        IFS= read -r -p 'Criar também acesso Xray separado (UUID)? [s/N] ' reply || reply=
        if [[ $reply =~ ^[sS]([iI][mM])?$ ]]; then
            xray_info=$(vps_ssh_api xray "$user" "$dias" 2>&1) ||
                xray_info='O SSH foi criado, mas não foi possível criar o acesso Xray.'
        fi
    fi
    rows=$(vps_ssh_active_rows)
    command -v clear >/dev/null && clear
    printf '\n%s\n' '╭─ ✅ USUÁRIO SSH CRIADO ─────────────'
    printf '│ 👤 Usuário      %s\n│ 🔑 Senha        %s\n│ 📅 Vencimento   %s (%s dias)\n│ 👥 Limite SSH   %s conexões\n' \
        "$user" "$senha" "$expiry" "$dias" "$limite"
    printf '%s\n' '╰───────────────────────────────────'
    printf '\n%s\n' '🔌 CONEXÕES ATIVAS QUE USAM O SSH LOCAL'
    if [[ -n $rows ]]; then printf '%s\n' "$rows"; else echo '  Nenhuma escuta compatível confirmada.'; fi
    echo 'ℹ️  Escuta ativa não confirma acesso de fora da VPS.'
    if [[ -n $xray_info ]]; then printf '\n🧩 XRAY · ACESSO SEPARADO (UUID)\n%s\n' "$xray_info"; fi
    if [[ -n $banner_notice ]]; then printf '\n⚠️  %s\n' "$banner_notice"; fi
    unset senha
    printf '\n'
    IFS= read -r -p 'Copie os dados com cuidado e pressione Enter...' reply || :
)
