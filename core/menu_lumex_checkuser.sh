#!/bin/bash
# CheckUser LumeX independente; sem processos de escuta ou API HTTP.
VPS_LXCU_DIR=/usr/local/libexec/vps-lumex-checkuser
VPS_LXCU_DROPIN=/etc/ssh/sshd_config.d/65-vps-lumex-checkuser.conf
VPS_LXCU_POLICY=/etc/ssh/sshd_config.d/00-vps-lumex-checkuser-policy.conf
VPS_LXCU_CONFIG=/etc/ssh/sshd_config
VPS_LXCU_STATE=/etc/vps-manager

vps_lxcu_c() {
    cat <<'C'
#include <string.h>
#include <unistd.h>
#define BASE "/usr/local/libexec/vps-lumex-checkuser"
int main(int argc, char **argv) {
    if (getuid() != geteuid() || getuid() < 1000 || getuid() >= 65534
        || argc != 3 || strcmp(argv[1], "-c") || strcmp(argv[2], BASE "/read-v1"))
        return 126;
    char *const args[] = {"/usr/bin/python3", "-I", BASE "/reader.py", 0};
    char *const env[] = {"LC_ALL=C", "PATH=/usr/bin:/bin", 0};
    execve(args[0], args, env);
    return 127;
}
C
}

vps_lxcu_python() {
    cat <<'PY'
"""Somente os dados da conta Unix que executa o subsistema."""
from pathlib import Path
import datetime as dt
import json
import os
import pwd
import re
import stat
import subprocess

STATE = "/etc/vps-manager"

def payload(uid, today):
    account = pwd.getpwuid(uid)
    if not 1000 <= uid < 65534 or not re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_.-]{0,31}", account.pw_name):
        raise ValueError("unmanaged")
    name = account.pw_name
    with os.fdopen(os.open(f"{STATE}/limite_{name}",
                           os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as marker:
        fs = os.fstat(marker.fileno())
        if not stat.S_ISREG(fs.st_mode) or fs.st_uid != 0 or fs.st_mode & 0o022:
            raise ValueError("untrusted limit")
        raw = marker.read(32)
    if not re.fullmatch(rb"[1-9][0-9]{0,4}\n?", raw) or not 1 <= int(raw) <= 65535:
        raise ValueError("invalid limit")
    chage = subprocess.run(["/usr/bin/chage", "-l", "--", name], capture_output=True,
                           text=True, check=True, timeout=4, env={"LC_ALL": "C", "PATH": "/usr/bin:/bin"})
    dates = [line.partition(":")[2].strip() for line in chage.stdout.splitlines()
             if re.match(r"^Account expires\s*:", line)]
    if len(dates) != 1:
        raise ValueError("unknown expiration")
    expiry = None if dates[0] == "never" else dt.datetime.strptime(dates[0], "%b %d, %Y").date()
    days = None if expiry is None else (expiry - today).days
    return {"schema": 1, "status": "ok", "username": name,
            "expiration_date": None if expiry is None else expiry.isoformat(),
            "expiration_days": None if days is None else max(0, days),
            "expired": days is not None and days <= 0, "limit_connections": int(raw)}

if __name__ == "__main__":
    try:
        if not Path(__file__).with_name("global-on").is_file():
            raise ValueError("disabled")
        result = payload(os.getuid(), dt.date.today())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        result = {"schema": 1, "status": "unavailable"}
    print(json.dumps(result, ensure_ascii=True, separators=(",", ":")))
PY
}

vps_lxcu_shell_of() {
    awk -F: -v name="$1" '$1==name {print $7; exit}' /etc/passwd
}

vps_lxcu_enabled() {
    local effective
    effective=$(/usr/sbin/sshd -T 2>/dev/null) || return 1
    grep -Fxq "subsystem lumex-checkuser-v1 $VPS_LXCU_DIR/read-v1" <<< "$effective"
}

vps_lxcu_install() (
    [[ $EUID == 0 && -x /usr/bin/python3 ]] || {
        echo 'São necessários root e Python 3.' >&2; return 1;
    }
    [[ -d /etc/ssh/sshd_config.d && ! -L /etc/ssh/sshd_config.d ]] || return 1
    local sshfd
    vps_lxcu_safe_dir "$VPS_LXCU_STATE" || return 1
    umask 077
    exec {sshfd}>"$VPS_LXCU_STATE/.ssh-banner.lock" && flock -w 5 "$sshfd" || return 1
    /usr/sbin/sshd -t || return 1
    if [[ -e $VPS_LXCU_DROPIN || -L $VPS_LXCU_DROPIN ]]; then
        vps_lxcu_safe_dir "$VPS_LXCU_DIR" && [[ ! -L $VPS_LXCU_DROPIN &&
            -x $VPS_LXCU_DIR/shell && -x $VPS_LXCU_DIR/read-v1 ]] && vps_lxcu_enabled || return 1
        # Preparar não troca o leitor legado nem altera seu estado de consulta.
        [[ ! -L $VPS_LXCU_DIR/reader.py ]] || return 1
        if [[ ${1:-} == preserve && -f $VPS_LXCU_DIR/reader.py ]]; then return 0; fi
        local upgrade
        upgrade=$(mktemp "$VPS_LXCU_DIR/.reader.XXXXXXXX") || return 1
        trap 'rm -f -- "$upgrade"' EXIT
        vps_lxcu_python > "$upgrade" && chmod 0644 "$upgrade" &&
            mv -fT -- "$upgrade" "$VPS_LXCU_DIR/reader.py"
        return
    fi
    [[ ${1:-} != update ]] || return 1
    [[ -x /usr/bin/cc ]] || {
        echo 'A primeira instalação requer um compilador C com bibliotecas estáticas.' >&2; return 1;
    }
    local tmp conf
    tmp=$(mktemp -d /var/tmp/vps-lxcu.XXXXXXXX) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    vps_lxcu_c > "$tmp/main.c" || return 1
    /usr/bin/cc -static -Os -Wall -Wextra -Werror -o "$tmp/shell" "$tmp/main.c" || return 1
    vps_lxcu_python > "$tmp/reader.py" || return 1
    # Diretório recém-criado, inalterável por contas SSH.
    [[ ! -e $VPS_LXCU_DIR && ! -L $VPS_LXCU_DIR ]] || return 1
    install -d -m 0755 -- "$VPS_LXCU_DIR" || return 1
    if ! install -m 0755 -- "$tmp/shell" "$VPS_LXCU_DIR/shell" ||
       ! install -m 0644 -- "$tmp/reader.py" "$VPS_LXCU_DIR/reader.py" ||
       ! ln -- "$VPS_LXCU_DIR/shell" "$VPS_LXCU_DIR/read-v1"; then
        rm -f -- "$VPS_LXCU_DIR/shell" "$VPS_LXCU_DIR/read-v1" "$VPS_LXCU_DIR/reader.py"
        rmdir -- "$VPS_LXCU_DIR"
        return 1
    fi
    if ! conf=$(mktemp /etc/ssh/sshd_config.d/.vps-lxcu.XXXXXXXX) ||
       ! printf 'Subsystem lumex-checkuser-v1 %s/read-v1\n' "$VPS_LXCU_DIR" > "$conf" ||
       ! ln -- "$conf" "$VPS_LXCU_DROPIN"; then
        [[ -z $conf ]] || rm -f -- "$conf"
        rm -f -- "$VPS_LXCU_DIR/shell" "$VPS_LXCU_DIR/read-v1" "$VPS_LXCU_DIR/reader.py"
        rmdir -- "$VPS_LXCU_DIR"
        return 1
    fi
    rm -f -- "$conf"
    if /usr/sbin/sshd -t && vps_lxcu_enabled &&
       { systemctl reload ssh.service || systemctl reload sshd.service; }; then
        return 0
    fi
    rm -f -- "$VPS_LXCU_DROPIN" "$VPS_LXCU_DIR/shell" "$VPS_LXCU_DIR/read-v1" "$VPS_LXCU_DIR/reader.py"
    rmdir -- "$VPS_LXCU_DIR"
    /usr/sbin/sshd -t && { systemctl reload ssh.service || systemctl reload sshd.service; } || :
    echo 'Registro SSH rejeitado; a configuração anterior foi restaurada.' >&2
    return 1
)

vps_lxcu_pam_safe() {
    /usr/bin/python3 -I - <<'PY_PAM'
from pathlib import Path
import re
import sys
base = Path("/etc/pam.d")
pending = ["sshd"]
seen = set()
try:
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        if not re.fullmatch(r"[A-Za-z0-9_.-]+", name) or name in (".", ".."):
            raise ValueError("unexpected PAM include")
        seen.add(name)
        for line in (base / name).read_text().splitlines():
            parts = line.partition("#")[0].split()
            if not parts:
                continue
            if any(part.rsplit("/", 1)[-1] == "pam_shells.so" for part in parts):
                raise ValueError("pam_shells ativo; não altere /etc/shells para contornar")
            if parts[0] == "@include" and len(parts) >= 2:
                pending.append(parts[1])
            elif len(parts) >= 3 and parts[1] in ("include", "substack"):
                pending.append(parts[2])
except (OSError, ValueError) as error:
    print(f"CheckUser: política PAM não aprovada ({error})", file=sys.stderr)
    sys.exit(1)
PY_PAM
}

vps_lxcu_account_config() {
    local effective name=$1
    # Validação auxiliar; Match por endereço pode ser diferente para o cliente real.
    effective=$(/usr/sbin/sshd -T -f "${2:-$VPS_LXCU_CONFIG}" -C "user=$name,host=localhost,addr=127.0.0.1,laddr=127.0.0.1,lport=22") || return 1
    grep -Fxq 'forcecommand none' <<< "$effective" &&
        grep -Eq '^maxsessions [1-9][0-9]*$' <<< "$effective" &&
        grep -Fxq 'permituserrc no' <<< "$effective" &&
        grep -Fxq 'permituserenvironment no' <<< "$effective" || return 1
}

vps_lxcu_lock() {
    local -n _lxcu_lockfd=$1
    local owner mode
    read -r owner mode < <(stat -c '%u %a' -- "$VPS_LXCU_STATE") || return 1
    [[ -d $VPS_LXCU_STATE && ! -L $VPS_LXCU_STATE && $owner == 0 && $mode =~ ^[0-7]{3,4}$ ]] || return 1
    (( (8#$mode & 8#022) == 0 )) || return 1
    exec {_lxcu_lockfd}< "$VPS_LXCU_STATE" && flock -w 5 "$_lxcu_lockfd"
}

vps_lxcu_safe_dir() {
    local owner mode
    [[ -d $1 && ! -L $1 ]] || return 1
    read -r owner mode < <(stat -c '%u %a' -- "$1") || return 1
    [[ $owner == 0 && $mode =~ ^[0-7]{3,4}$ ]] && (( (8#$mode & 8#022) == 0 ))
}

vps_lxcu_on() {
    [[ -f $VPS_LXCU_DIR/global-on && ! -L $VPS_LXCU_DIR/global-on ]]
}

vps_lxcu_candidates() {
    local name shell marker uid
    for marker in "$VPS_LXCU_STATE"/limite_*; do
        [[ -f $marker && ! -L $marker ]] || continue
        name=${marker##*/limite_}
        uid=$(vps_ssh_local_uid "$name") || continue
        awk -F: -v uid="$uid" '$3==uid {n++} END {exit n!=1}' /etc/passwd || continue
        shell=$(vps_lxcu_shell_of "$name")
        [[ $shell == /bin/false || $shell == "$VPS_LXCU_DIR/shell" ]] || continue
        printf '%s\n' "$name"
    done
}

# Only the manager's policy is replaced. Validate the full SSH config with
# the candidate in the same include order before putting it in service.
vps_lxcu_policy() (
    local dir=${VPS_LXCU_POLICY%/*} stage file name old='' fd
    vps_lxcu_safe_dir "$dir" || return 1
    [[ ! -L $VPS_LXCU_CONFIG && -f $VPS_LXCU_CONFIG && ! -L $VPS_LXCU_POLICY ]] || return 1
    umask 077
    exec {fd}>"$VPS_LXCU_STATE/.ssh-banner.lock" && flock -w 5 "$fd" || return 1
    stage=$(mktemp -d "$dir/.checkuser.XXXXXXXX") || return 1
    trap 'rm -rf -- "$stage"' EXIT
    [[ ! -e $VPS_LXCU_POLICY ]] || {
        [[ $(head -n1 "$VPS_LXCU_POLICY") == '# Gerenciado pelo CheckUser LumeX' ]] || return 1
        cp -p -- "$VPS_LXCU_POLICY" "$stage/old" || return 1
        old=$stage/old
    }
    for file in "$dir"/*.conf; do
        [[ -e $file && $file != "$VPS_LXCU_POLICY" ]] || continue
        ln -s -- "$file" "$stage/${file##*/}" || return 1
    done
    file="$stage/${VPS_LXCU_POLICY##*/}"
    {
        printf '%s\n' '# Gerenciado pelo CheckUser LumeX'
        for name; do
            vps_ssh_local_uid "$name" >/dev/null || return 1
            printf 'Match User %s\n    PermitUserRC no\n' "$name"
        done
    } > "$file" || return 1
    awk -v dir="$dir" -v stage="$stage" '
        tolower($1)=="include" && $2==dir "/*.conf" && (NF==2 || $3 ~ /^#/) {
            print "Include " stage "/*.conf"; n++; next
        }
        {print}
        END {exit n!=1}
    ' "$VPS_LXCU_CONFIG" > "$stage/main" || {
        echo 'Include padrão do OpenSSH não encontrado; nenhuma regra foi aplicada.' >&2
        return 1
    }
    /usr/sbin/sshd -t -f "$stage/main" || return 1
    if [[ -n $old ]] && cmp -s -- "$old" "$file"; then return 0; fi
    chmod 0644 "$file" && mv -fT -- "$file" "$VPS_LXCU_POLICY" || return 1
    if /usr/sbin/sshd -t -f "$VPS_LXCU_CONFIG" &&
       { systemctl reload ssh.service || systemctl reload sshd.service; }; then return 0; fi
    if [[ -n $old ]]; then mv -fT -- "$old" "$VPS_LXCU_POLICY" || return 1
    else rm -f -- "$VPS_LXCU_POLICY" || return 1; fi
    /usr/sbin/sshd -t -f "$VPS_LXCU_CONFIG" &&
       { systemctl reload ssh.service || systemctl reload sshd.service; } || :
    echo 'Política do CheckUser rejeitada; arquivo anterior restaurado.' >&2
    return 1
)

vps_lxcu_prepare_account() (
    local name=$1 mode_action=${2:-activate} uid marker owner mode current response acl grant=0
    uid=$(vps_ssh_local_uid "$name") || return 1
    marker="$VPS_LXCU_STATE/limite_$name"
    [[ -f $marker && ! -L $marker ]] || return 1
    current=$(vps_lxcu_shell_of "$name")
    [[ $current == /bin/false || $current == "$VPS_LXCU_DIR/shell" ]] || return 1
    vps_lxcu_account_config "$name" || {
        echo "$name: política SSH incompatível (MaxSessions, ForceCommand, PermitUserRC ou PermitUserEnvironment)." >&2
        return 1
    }
    read -r owner mode < <(stat -c '%u %a' -- "$marker") || return 1
    [[ $owner == 0 && $mode =~ ^[0-7]{3,4}$ ]] && (( (8#$mode & 8#022) == 0 )) || return 1
    if ! runuser -u "$name" -- test -r "$marker"; then
        runuser -u "$name" -- test -x "$VPS_LXCU_STATE" || {
            echo "$name: o diretório dos limites não permite travessia." >&2; return 1;
        }
        acl=$(getfacl -np -- "$marker") || return 1
        if grep -Eq '^(user:[0-9]+:|group:[0-9]+:|mask:)' <<< "$acl"; then
            echo "$name: ACL existente preservada; o limite não está legível para a própria conta." >&2
            return 1
        fi
        setfacl -m "u:$uid:r--" -- "$marker" || return 1
        grant=1
    fi
    # Executa o mesmo leitor localmente, sem habilitar a consulta SSH antes da validação.
    if response=$(runuser -u "$name" -- /usr/bin/python3 -I -c '
import datetime, os, runpy, sys
result = runpy.run_path(sys.argv[1])["payload"](os.getuid(), datetime.date.today())
if result.get("status") == "ok":
    print(result["username"])
' "$VPS_LXCU_DIR/reader.py" 2>/dev/null) && [[ $response == "$name" ]] &&
       { [[ $mode_action == prepare || $current == "$VPS_LXCU_DIR/shell" ]] || usermod --shell "$VPS_LXCU_DIR/shell" -- "$name"; }; then
        return 0
    fi
    if (( grant )); then setfacl --restore=- <<< "$acl" || setfacl -x "u:$uid" -- "$marker" || :; fi
    echo "$name: não foi possível confirmar vencimento e limite com a permissão da própria conta." >&2
    return 1
)

vps_lxcu_ready() {
    [[ -x $VPS_LXCU_DIR/shell && -r $VPS_LXCU_DIR/reader.py &&
       -f $VPS_LXCU_POLICY && ! -L $VPS_LXCU_POLICY ]] &&
        [[ $(head -n1 "$VPS_LXCU_POLICY") == '# Gerenciado pelo CheckUser LumeX' ]]
}

vps_lxcu_dependencies() {
    local -a packages=()
    if ! command -v getfacl >/dev/null || ! command -v setfacl >/dev/null; then
        packages+=(acl)
    fi
    if [[ ! -e $VPS_LXCU_DROPIN ]]; then
        if [[ ! -x /usr/bin/cc ]] || [[ ! -r $(/usr/bin/cc -print-file-name=libc.a) ]]; then
            packages+=(gcc libc6-dev)
        fi
    fi
    if (( ${#packages[@]} )); then
        command -v apt-get >/dev/null &&
            { DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get install --no-install-recommends -y "${packages[@]}" ||
              { apt-get update && DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get install --no-install-recommends -y "${packages[@]}"; }; } ||
            { echo 'Não foi possível instalar as dependências do CheckUser.' >&2; return 1; }
    fi
    command -v getfacl >/dev/null && command -v setfacl >/dev/null
}

vps_lxcu_sync() (
    local action=${1:-sync} target=${2:-} fd name ok=0 failures=0 mode_action=prepare
    local -a names=()
    case $action in install|on|off|sync|prune) ;; *) return 1 ;; esac
    [[ $EUID == 0 ]] || { echo 'Abra o Manager como root.' >&2; return 1; }
    vps_lxcu_lock fd || return 1
    if [[ $action == off ]]; then
        vps_lxcu_safe_dir "$VPS_LXCU_DIR" && rm -f -- "$VPS_LXCU_DIR/global-on"
        return
    fi
    # Remover entradas obsoletas mesmo se o recurso tiver sido desligado.
    if [[ $action == prune && ! -f $VPS_LXCU_POLICY ]]; then return 0; fi
    if [[ $action == sync ]] && ! vps_lxcu_ready; then return 0; fi
    if [[ $action == on ]] && ! vps_lxcu_ready; then
        echo 'Use primeiro a opção [01] para instalar o CheckUser LumeX.' >&2
        return 1
    fi
    mapfile -t names < <(vps_lxcu_candidates)
    if [[ $action == prune ]]; then vps_lxcu_policy "${names[@]}"; return; fi
    vps_lxcu_pam_safe || return 1
    if [[ $action == install ]]; then
        vps_lxcu_dependencies && vps_lxcu_install preserve || return 1
    elif ! command -v getfacl >/dev/null || ! command -v setfacl >/dev/null; then
        echo 'Pacote acl ausente. Use a opção [01] para reparar a instalação.' >&2
        return 1
    fi
    if [[ $action == on ]] || vps_lxcu_on; then mode_action=activate; fi
    if [[ $action == on ]]; then
        local old_reader='' activation_done=0
        # Preserve the old, individually configured reader if migration fails.
        if vps_lxcu_safe_dir "$VPS_LXCU_DIR" &&
           [[ -f $VPS_LXCU_DIR/reader.py && ! -L $VPS_LXCU_DIR/reader.py ]]; then
            old_reader=$(mktemp "$VPS_LXCU_DIR/.previous.XXXXXXXX") || return 1
            trap '
                if (( ! activation_done )); then
                    mv -fT -- "$old_reader" "$VPS_LXCU_DIR/reader.py" ||
                        echo "Não foi possível restaurar o leitor anterior." >&2
                else rm -f -- "$old_reader"; fi
            ' EXIT
            if ! cp -p -- "$VPS_LXCU_DIR/reader.py" "$old_reader"; then
                trap - EXIT
                rm -f -- "$old_reader"
                return 1
            fi
        fi
        if ! vps_lxcu_install update; then
            echo 'O leitor não pôde ser atualizado. Confira a instalação na opção [01].' >&2
            return 1
        fi
    fi
    vps_lxcu_policy "${names[@]}" || return 1
    for name in "${names[@]}"; do
        [[ -z $target || $name == "$target" ]] || continue
        if vps_lxcu_prepare_account "$name" "$mode_action"; then ((ok+=1)); else ((failures+=1)); fi
    done
    if [[ -n $target ]] && (( ! ok )); then return 1; fi
    if [[ $action == install || $action == on ]]; then
        printf '%s\n' "$ok conta(s) pronta(s); $failures com pendências."
    fi
    if [[ $action == on ]]; then
        (( ok || ${#names[@]} == 0 )) || return 1
        local flag
        flag=$(mktemp "$VPS_LXCU_DIR/.enabled.XXXXXXXX") || return 1
        chmod 0644 "$flag" && mv -fT -- "$flag" "$VPS_LXCU_DIR/global-on" || {
            rm -f -- "$flag"; return 1;
        }
        activation_done=1
    fi
    return 0
)

vps_cu_choose_mode() {
    local -n selected_mode=$1
    local choice idx
    local -a modes=(DTPROTO_TCP V2RAY VLESS VMESS TROJAN SHADOWSOCKS WIREGUARD HYSTERIA1 HYSTERIA2 UDP_CUSTOM OVPN_PROXY OVPN_SSL OVPN_TCP OVPN_UDP OVPN_WS OVPN_WSS MASTERDNS_SOCKS5)
    local -a names=('LXPROTO TCP' V2RAY VLESS VMESS TROJAN SHADOWSOCKS WIREGUARD 'HYSTERIA 1' 'HYSTERIA 2' 'UDP CUSTOM' 'OPENVPN PROXY' 'OPENVPN SSL' 'OPENVPN TCP' 'OPENVPN UDP' 'OPENVPN WS' 'OPENVPN WSS' 'MASTERDNS SOCKS5')
    local -a options=()
    for idx in "${!names[@]}"; do options+=("$((idx+1))" "${names[idx]}"); done
    while :; do
        [[ ! -t 1 ]] || clear
        vmt_init; vmt_submenu_open; vmt_submenu_title 'MINHA CONTA · PROTOCOLO'
        vmt_group 'ESCOLHA O MODO DO PERFIL' "${options[@]}"
        vmt_group 'NAVEGAÇÃO' 0 'VOLTAR'
        vmt_prompt; IFS= read -r choice || return 1
        vmt_after_box_input; vmt_normalize_choice choice
        [[ $choice != 0 ]] || return 1
        if [[ $choice =~ ^([1-9]|1[0-7])$ ]]; then
            selected_mode=${modes[choice-1]}
            return 0
        fi
        vps_ssh_notice error 'Escolha um número de 01 a 17.'
    done
}

vps_cu_accounts() {
    local op modo perfil usuario vence limite plano registro confirm
    local cli=/usr/local/sbin/lumex-checkuser-v2
    local -a extra
    vps_cu2_auto || { vps_ssh_notice error 'Falha ao preparar a API de contas.'; vps_ssh_pause; return; }
    while :; do
        [[ ! -t 1 ]] || clear
        vmt_init; vmt_submenu_open; vmt_submenu_title 'MINHA CONTA · CHECKUSER 2.0'
        vmt_submenu_info 'Códigos individuais por perfil e protocolo'
        vmt_group 'GERENCIAMENTO' 1 'EMITIR OU SUBSTITUIR CÓDIGO' 2 'LISTAR CONTAS' 3 'REVOGAR CÓDIGO'
        vmt_group 'NAVEGAÇÃO' 0 'VOLTAR AO CHECKUSER'
        vmt_prompt; IFS= read -r op || return 0
        vmt_after_box_input; vmt_normalize_choice op
        case $op in
            0) return 0 ;;
            1)
                vps_cu_choose_mode modo || continue
                vps_ssh_form_start "EMITIR CÓDIGO · $modo"
                extra=()
                vps_ssh_ask perfil 'ID DO PERFIL NO PAINEL:' || continue
                vps_ssh_ask usuario 'USUÁRIO:' || continue
                vps_ssh_ask vence 'PRIMEIRO DIA VENCIDO (AAAA-MM-DD OU ENTER):' || continue
                vps_ssh_ask limite 'LIMITE DE CONEXÕES (OU ENTER):' || continue
                vps_ssh_ask plano 'PLANO (OU ENTER):' || continue
                if [[ ! $perfil =~ ^[A-Za-z0-9_.-]{1,96}$ || ! $usuario =~ ^[A-Za-z0-9_.-]{1,32}$ ||
                      ( -n $limite && ! $limite =~ ^[1-9][0-9]{0,4}$ ) ]]; then
                    vps_ssh_notice error 'Perfil, usuário ou limite inválido.'
                else
                    [[ -z $limite ]] || extra+=("--limite=$limite")
                    vps_ssh_ask confirm 'Emitir e invalidar o código anterior desta conta? [s/N]' || continue
                    [[ $confirm =~ ^[sS]$ ]] || continue
                    "$cli" emitir "--vence=$vence" "--plano=$plano" "${extra[@]}" -- "$modo" "$perfil" "$usuario" ||
                        vps_ssh_notice error 'Falha na emissão. Confira os dados.'
                fi ;;
            2) vps_ssh_form_start 'CONTAS VINCULADAS'; "$cli" listar ;;
            3)
                vps_ssh_form_start 'REVOGAR CÓDIGO'
                "$cli" listar
                vps_ssh_ask registro 'REGISTRO (MODO/PERFIL/USUÁRIO):' || continue
                vps_ssh_ask confirm 'Revogar o código deste registro? [s/N]' || continue
                [[ $confirm =~ ^[sS]$ ]] || continue
                "$cli" revogar -- "$registro" || vps_ssh_notice error 'Falha ao revogar.' ;;
            *) continue ;;
        esac
        vps_ssh_pause
    done
}

vps_lumex_checkuser_menu() {
    local VMT_SCREEN=lumex-checkuser VMT_SUBMENU=1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local choice confirm status label
    while :; do
        [[ ! -t 1 ]] || clear
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'CHECKUSER LUMEX'
        status='OFF'; label='ATIVAR CHECKUSER PARA TODOS OS CLIENTES SSH'
        if vps_lxcu_on; then status='ON'; label='DESATIVAR CHECKUSER'; fi
        if ! vps_lxcu_ready && [[ $status == OFF ]]; then status='NÃO INSTALADO'; fi
        vmt_submenu_info "CheckUser global: $status"
        vmt_submenu_info 'Sessões SSH · sem porta nova. API 2.0 opcional.'
        vmt_group 'GERENCIAMENTO' 1 'INSTALAR CHECKUSER LUMEX' 2 "$label" 3 'CHECKUSER LXPROTO · BHTTP / XHTTP' 4 'MINHA CONTA · CÓDIGOS 2.0' 5 'CONFIGURAR HTTPS AUTOMÁTICO · 2053'
        vmt_group 'NAVEGAÇÃO' 0 'VOLTAR AO MENU PRINCIPAL'
        vmt_prompt
        IFS= read -r choice || return 0
        vmt_after_box_input
        vmt_normalize_choice choice
        case $choice in
            0) return 0 ;;
            1)
                vps_ssh_form_start 'INSTALAR CHECKUSER LUMEX'
                vps_ssh_ask confirm 'Preparar dependências e permissões das contas SSH? [s/N]:' || return 0
                [[ $confirm =~ ^[sS]([iI][mM])?$ ]] || continue
                if vps_lxcu_sync install; then
                    vps_ssh_notice ok 'Instalação concluída. Use [02] para mudar o estado global.'
                else
                    vps_ssh_notice error 'Instalação não concluída. Confira o diagnóstico acima.'
                fi
                vps_ssh_pause ;;
            2)
                vps_ssh_form_start "$label"
                vps_ssh_ask confirm 'Confirma a alteração global? [s/N]:' || return 0
                [[ $confirm =~ ^[sS]([iI][mM])?$ ]] || continue
                if [[ $status == ON ]]; then
                    vps_lxcu_sync off && vps_ssh_notice ok 'Consulta desativada; conexões não foram encerradas.' ||
                        vps_ssh_notice error 'Não foi possível desativar.'
                elif vps_lxcu_sync on; then
                    vps_ssh_notice ok 'CheckUser ligado para contas SSH prontas, inclusive novas contas do menu.'
                else
                    vps_ssh_notice error 'Ativação global não concluída. Confira o diagnóstico acima.'
                fi
                vps_ssh_pause ;;
            3) vps_lxproto_menu ;;
            4) vps_cu_accounts ;;
            5)
                vps_ssh_form_start 'CHECKUSER · HTTPS 2053'
                echo 'Verificando as APIs e o certificado do painel...'
                /usr/bin/python3 -I -B "${VMT_PROGRAMS[checkuser_https.py]}" ||
                    vps_ssh_notice error 'HTTPS não confirmado. Confira o diagnóstico acima.'
                vps_ssh_pause ;;
        esac
    done
}
