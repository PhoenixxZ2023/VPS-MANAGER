#!/bin/bash
# CheckUser LumeX independente; sem processos de escuta ou API HTTP.
VPS_LXCU_DIR=/usr/local/libexec/vps-lumex-checkuser
VPS_LXCU_DROPIN=/etc/ssh/sshd_config.d/65-vps-lumex-checkuser.conf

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
    [[ $EUID == 0 && -x /usr/bin/cc && -x /usr/bin/python3 ]] || {
        echo 'São necessários root, compilador C estático e Python 3.' >&2; return 1;
    }
    [[ -d /etc/ssh/sshd_config.d && ! -L /etc/ssh/sshd_config.d ]] || return 1
    vps_lxcu_lock fd || return 1
    /usr/sbin/sshd -t || return 1
    if [[ -e $VPS_LXCU_DROPIN || -L $VPS_LXCU_DROPIN ]]; then
        [[ -x $VPS_LXCU_DIR/shell && -x $VPS_LXCU_DIR/read-v1 && -f $VPS_LXCU_DIR/reader.py ]] && vps_lxcu_enabled
        return
    fi
    local tmp conf fd
    umask 077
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
    effective=$(/usr/sbin/sshd -T -C "user=$name,host=localhost,addr=127.0.0.1,laddr=127.0.0.1,lport=22") || return 1
    grep -Fxq 'forcecommand none' <<< "$effective" &&
        grep -Eq '^maxsessions [1-9][0-9]*$' <<< "$effective" &&
        grep -Fxq 'permituserrc no' <<< "$effective" &&
        grep -Fxq 'permituserenvironment no' <<< "$effective" || return 1
    if grep -Fxq 'usepam yes' <<< "$effective"; then vps_lxcu_pam_safe; fi
}

vps_lxcu_lock() {
    local -n _lxcu_lockfd=$1
    local owner mode
    read -r owner mode < <(stat -c '%u %a' -- /etc/vps-manager) || return 1
    [[ -d /etc/vps-manager && ! -L /etc/vps-manager && $owner == 0 && $mode =~ ^[0-7]{3,4}$ ]] || return 1
    (( (8#$mode & 8#022) == 0 )) || return 1
    exec {_lxcu_lockfd}< /etc/vps-manager && flock -w 5 "$_lxcu_lockfd"
}

vps_lxcu_drop_grant() {
    local marker=$1 uid=$2 acl
    acl=$(getfacl -cn -- "$marker") || return 1
    # Se a única ACL extra é a que criamos, remova também a máscara residual.
    if ! grep -Ev "^user:$uid:" <<< "$acl" | grep -Eq '^(user:[0-9]+:|group:[0-9]+:)'; then
        setfacl -b -- "$marker"
    else
        setfacl -x "u:$uid" -- "$marker"
    fi
}

vps_lxcu_change_account() (
    local action=$1 name=$2 uid marker owner mode current response fd
    [[ $EUID == 0 ]] && command -v setfacl >/dev/null && command -v getfacl >/dev/null || {
        echo 'Precisa de root e do pacote acl (getfacl/setfacl).' >&2; return 1;
    }
    uid=$(vps_ssh_local_uid "$name") || return 1
    awk -F: -v uid="$uid" '$3==uid {n++} END {exit n!=1}' /etc/passwd || return 1
    marker="/etc/vps-manager/limite_$name"
    umask 077
    vps_lxcu_lock fd || return 1
    current=$(vps_lxcu_shell_of "$name") || return 1
    if [[ $action == disable ]]; then
        [[ $current == "$VPS_LXCU_DIR/shell" ]] || return 1
        usermod --shell /bin/false -- "$name" || return 1
        if [[ -f $marker && ! -L $marker ]]; then
            vps_lxcu_drop_grant "$marker" "$uid" || { echo 'Shell revertido; confira a ACL do limite.' >&2; return 1; }
        fi
        return 0
    fi
    [[ $action == enable && $current == /bin/false && -f $marker && ! -L $marker ]] || return 1
    [[ -x $VPS_LXCU_DIR/shell && -x $VPS_LXCU_DIR/read-v1 && -f $VPS_LXCU_DIR/reader.py ]] && vps_lxcu_enabled || return 1
    if ! vps_lxcu_account_config "$name"; then
        echo 'A conta exige MaxSessions > 0, ForceCommand desativado e PermitUserRC/PermitUserEnvironment no. Confira também o PAM.' >&2
        return 1
    fi
    read -r owner mode < <(stat -c '%u %a' -- "$marker") || return 1
    [[ $owner == 0 && $mode =~ ^[0-7]{3,4}$ && $mode != *[1-7] ]] || return 1
    (( (8#$mode & 8#022) == 0 )) || return 1
    # Não recalcule a máscara para ACLs que pertencem a outro gerenciador.
    local acl
    acl=$(getfacl -cn -- "$marker") || return 1
    if grep -Eq '^(user:[0-9]+:|group:[0-9]+:|mask:)' <<< "$acl"; then return 1; fi
    setfacl -m "u:$uid:r--" -- "$marker" || return 1
    if ! response=$(runuser -u "$name" -- "$VPS_LXCU_DIR/shell" -c "$VPS_LXCU_DIR/read-v1") ||
       ! grep -Fq '"status":"ok"' <<< "$response" ||
       ! grep -Fq '"username":"'"$name"'"' <<< "$response" ||
       ! usermod --shell "$VPS_LXCU_DIR/shell" -- "$name"; then
        vps_lxcu_drop_grant "$marker" "$uid" || :
        return 1
    fi
)

vps_lumex_checkuser_menu() {
    local VMT_SCREEN=lumex-checkuser VMT_SUBMENU=1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local choice user confirm status result
    while :; do
        [[ ! -t 1 ]] || clear
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'CHECKUSER LUMEX'
        status='NÃO REGISTRADO'
        vps_lxcu_enabled && status='CONFIGURADO (confirmar sessão)'
        vmt_submenu_info "Subsistema SSH: $status"
        vmt_submenu_info 'Sem porta nova; utiliza a sessão SSH autenticada.'
        vmt_group 'GERENCIAMENTO' 1 'REGISTRAR SUBSISTEMA NO OPENSSH' \
            2 'HABILITAR UMA CONTA SSH' 3 'DESABILITAR UMA CONTA SSH' \
            4 'CONFERIR CONTA NO SERVIDOR'
        vmt_group 'NAVEGAÇÃO' 0 'VOLTAR AO MENU PRINCIPAL'
        vmt_prompt
        IFS= read -r choice || return 0
        vmt_after_box_input
        vmt_normalize_choice choice
        case $choice in
            0) return 0 ;;
            1)
                vps_ssh_form_start 'REGISTRAR SUBSISTEMA CHECKUSER LUMEX'
                vps_ssh_ask confirm 'Validar e recarregar a configuração do OpenSSH? [s/N]:' || return
                [[ $confirm =~ ^[sS]([iI][mM])?$ ]] || continue
                if vps_lxcu_install; then vps_ssh_notice ok 'Subsistema configurado. Ative uma conta para testar.';
                else vps_ssh_notice error 'Não foi possível registrar o subsistema.'; fi
                vps_ssh_pause ;;
            2|3|4)
                vps_ssh_form_start 'CONTA SSH · CHECKUSER LUMEX'
                vps_ssh_ask user 'Usuário (0 para voltar):' || return
                [[ $user == 0 ]] && continue
                if ! vps_ssh_local_uid "$user" >/dev/null; then
                    vps_ssh_notice error 'Conta inexistente ou inválida.'; vps_ssh_pause; continue
                fi
                if [[ $choice == 4 ]]; then
                    if [[ $(vps_lxcu_shell_of "$user") == "$VPS_LXCU_DIR/shell" ]] &&
                       result=$(runuser -u "$user" -- "$VPS_LXCU_DIR/shell" -c "$VPS_LXCU_DIR/read-v1"); then
                        vmt_draw_legacy <<< "$result"
                    else vps_ssh_notice error 'Conta ainda não habilitada.'; fi
                    vps_ssh_pause; continue
                fi
                vps_ssh_ask confirm 'Confirma mudar o CheckUser somente para esta conta? [s/N]:' || return
                [[ $confirm =~ ^[sS]([iI][mM])?$ ]] || continue
                if [[ $choice == 2 ]]; then
                    vps_lxcu_change_account enable "$user" && vps_ssh_notice ok 'Consulta habilitada nesta conta.' ||
                        vps_ssh_notice error 'Não foi possível habilitar; confira os pré-requisitos.'
                else
                    vps_lxcu_change_account disable "$user" && vps_ssh_notice ok 'Consulta desabilitada nesta conta.' ||
                        vps_ssh_notice error 'Não foi possível concluir a desativação.'
                fi
                vps_ssh_pause ;;
        esac
    done
}
