#!/usr/bin/env bash
# LXPROTO uses a dedicated loopback broker, never the legacy Multi-App API.
VPS_LXPROTO_LIB=/usr/local/lib/lumex-lxproto-checkuser
VPS_LXPROTO_STATE=/var/lib/lumex-lxproto-checkuser
VPS_LXPROTO_UNIT=/etc/systemd/system/lumex-lxproto-checkuser.service
VPS_LXPROTO_DROPIN=/etc/systemd/system/vps-btun-core.service.d/91-lumex-lxproto-checkuser.conf
VPS_LXPROTO_SOCKET=/run/lumex-btun-checkuser/sessions.sock

vps_lxproto_status() {
    if [[ ! -f $VPS_LXPROTO_UNIT || ! -f $VPS_LXPROTO_DROPIN ]]; then
        echo 'NÃO INSTALADO'
    elif ! systemctl is-active --quiet lumex-lxproto-checkuser.service; then
        echo 'OFF · API local parada'
    elif [[ ! -S $VPS_LXPROTO_SOCKET ]]; then
        echo 'AGUARDANDO · inicie LXPROTO BHTTP/XHTTP no menu BTUN'
    else
        echo 'ON · API local e contador ativos; HTTPS externo não verificado'
    fi
}

vps_lxproto_token() {
    local action=$1 name=$2 hours=${3:-12}
    [[ $EUID == 0 && -x /usr/bin/python3 && -r $VPS_LXPROTO_LIB/tokens.py ]] || {
        echo 'Instale primeiro o CheckUser LXPROTO.' >&2; return 1;
    }
    [[ $action == issue || $action == revoke ]] || return 1
    [[ $name =~ ^[A-Za-z_][A-Za-z0-9_-]{0,31}$ ]] || return 1
    [[ $hours =~ ^([1-9]|1[0-9]|2[0-4])$ ]] || return 1
    /usr/bin/python3 -I "$VPS_LXPROTO_LIB/tokens.py" "$action" "$name" --hours "$hours"
}

# Before blocking or deleting a managed account, revoke any issued credential.
# No existing LXPROTO install means there is nothing to revoke.
vps_lxproto_revoke_existing() {
    local name=$1
    [[ -e $VPS_LXPROTO_STATE/tokens.json ]] || return 0
    [[ $name =~ ^[A-Za-z_][A-Za-z0-9_-]{0,31}$ ]] || return 0
    vps_lxproto_token revoke "$name"
}

vps_lxproto_toggle() {
    [[ $EUID == 0 && -f $VPS_LXPROTO_UNIT && -f $VPS_LXPROTO_DROPIN ]] || return 1
    if systemctl is-active --quiet lumex-lxproto-checkuser.service; then
        systemctl disable --now lumex-lxproto-checkuser.service
    else
        systemctl start lumex-lxproto-checkuser.service &&
            systemctl is-active --quiet lumex-lxproto-checkuser.service &&
            systemctl enable lumex-lxproto-checkuser.service
    fi
}

# The caller uses an OR list, so Bash ignores errexit throughout the function.
vps_lxproto_commit_install() (
    local binary=$1 src=$2 gid=$3 work=$4 core_unit=$5
    local installed=0 wrote_unit=0 wrote_dropin=0 wrote_lib=0 wrote_state=0
    trap '
        if (( ! installed )); then
            (( ! wrote_dropin )) || rm -f -- "$VPS_LXPROTO_DROPIN"
            (( ! wrote_unit )) || rm -f -- "$VPS_LXPROTO_UNIT"
            (( ! wrote_lib )) || rm -rf -- "$VPS_LXPROTO_LIB"
            (( ! wrote_state )) || rmdir -- "$VPS_LXPROTO_STATE"
            systemctl daemon-reload || :
        fi
    ' EXIT
    install -d -o root -g root -m 0755 "$VPS_LXPROTO_LIB" || return 1
    wrote_lib=1
    install -d -o root -g lumex-checkuser -m 0750 "$VPS_LXPROTO_STATE" || return 1
    wrote_state=1
    install -o root -g root -m 0755 "$binary" "$VPS_LXPROTO_LIB/btun-core" || return 1
    install -o root -g root -m 0644 "$src/api/checkuser.py" "$src/api/tokens.py" \
        "$src/deploy/nginx-location.conf" "$src/deploy/nginx-checkuser-2053.conf" "$VPS_LXPROTO_LIB/" || return 1
    {
        echo '# Gerenciado pelo VPS-MANAGER: CheckUser LXPROTO'
        cat "$src/deploy/lumex-lxproto-checkuser.service" || return 1
    } > "$work/api.service" || return 1
    install -d -o root -g root -m 0755 "${VPS_LXPROTO_DROPIN%/*}" || return 1
    {
        echo '# Gerenciado pelo VPS-MANAGER: CheckUser LXPROTO'
        sed "s/@CHECKUSER_GID@/$gid/g" "$src/deploy/91-lumex-lxproto-checkuser.conf" || return 1
    } > "$work/core.conf" || return 1
    install -o root -g root -m 0644 "$work/api.service" "$VPS_LXPROTO_UNIT" || return 1
    wrote_unit=1
    install -o root -g root -m 0644 "$work/core.conf" "$VPS_LXPROTO_DROPIN" || return 1
    wrote_dropin=1
    systemd-analyze verify "$VPS_LXPROTO_UNIT" "$core_unit" || return 1
    systemctl daemon-reload || return 1
    installed=1
)

vps_lxproto_install() (
    set -u
    local archive=$1 expected='244d3e183296b71af4e2c9872d0fcd40a8a8a7882c715324207ab9bd2be04d05' work src arch binary gid uid p name
    local bs_dir bs_units bs_pam bs_prefix bs_sig
    [[ $EUID == 0 && -f $archive && ! -L $archive ]] || {
        echo 'Informe um pacote regular e execute como root.' >&2; return 1;
    }
    for p in unzip curl ss systemctl systemd-analyze sha256sum flock python3; do command -v "$p" >/dev/null || return 1; done
    exec 9>/run/lock/vps-manager-btun21.lock || return 1
    flock -n 9 || { echo 'Outro ajuste BTUN está em andamento.' >&2; return 1; }
    btun_stack_paths
    btun_stack_owned_unit core && btun_stack_owned_unit routing && btun_stack_owned_dir ||
        { echo 'Configure BTUN Completo (menussh → 2 → 21) primeiro.' >&2; return 1; }
    # Refuse custom unit overrides and the old LAB registration.
    [[ $(systemctl show vps-btun-core.service -p FragmentPath --value) == "$(btun_stack_unit_path core)" ]] || return 1
    if [[ -f $VPS_LXPROTO_UNIT && -f $VPS_LXPROTO_DROPIN && -x $VPS_LXPROTO_LIB/btun-core ]] &&
       grep -Fxq '# Gerenciado pelo VPS-MANAGER: CheckUser LXPROTO' "$VPS_LXPROTO_UNIT" &&
       grep -Fxq '# Gerenciado pelo VPS-MANAGER: CheckUser LXPROTO' "$VPS_LXPROTO_DROPIN"; then
        echo 'Já instalado. Use [02] neste submenu para ligar ou desligar a API.'
        return 0
    fi
    [[ -z $(systemctl show vps-btun-core.service -p DropInPaths --value) ]] ||
        { echo 'O núcleo tem complementos systemd; nenhuma configuração foi alterada.' >&2; return 1; }
    for name in core routing dt-bhttp dt-xhttp; do
        case "$(systemctl show "vps-btun-$name.service" -p ActiveState --value)" in
            inactive|failed) ;;
            *) echo 'Pare os perfis LXPROTO e o núcleo BTUN pelo menu 21 antes da instalação.' >&2; return 1 ;;
        esac
    done
    for p in "$VPS_LXPROTO_UNIT" "$VPS_LXPROTO_DROPIN" "$VPS_LXPROTO_LIB" "$VPS_LXPROTO_STATE" \
        /run/lumex-btun-checkuser /etc/systemd/system/lumex-checkuser-lab.service; do
        [[ ! -e $p && ! -L $p ]] || { echo "Arquivo ou diretório existente: $p" >&2; return 1; }
    done
    local sockets
    sockets=$(ss -H -lnt 'sport = :18443') || return 1
    [[ -z $sockets ]] || { echo 'A porta local 18443 já está ocupada.' >&2; return 1; }
    work=$(mktemp -d /var/tmp/lumex-lxproto.XXXXXXXX) || return 1
    trap 'rm -rf -- "$work"' EXIT
    # Copy before verifying, so bytes cannot be swapped after checksum verification.
    cp -- "$archive" "$work/pacote.zip" || return 1
    printf '%s  %s\n' "$expected" "$work/pacote.zip" | sha256sum -c --status - ||
        { echo 'O SHA-256 do pacote não corresponde a esta revisão do Manager.' >&2; return 1; }
    unzip -q "$work/pacote.zip" -d "$work" || return 1
    src="$work/CheckUser-LXPROTO-Servidor"
    arch=$(uname -m) || return 1; binary="$src/bin/btun-core-$arch"
    if [[ ! -f $binary ]]; then
        command -v go >/dev/null || { echo 'Instale Go, gcc e cabeçalhos PAM para compilar nesta arquitetura.' >&2; return 1; }
        (cd "$src" && GOTOOLCHAIN=local GOPROXY=off GOSUMDB=off bash build-core.sh) || return 1
    fi
    [[ -f $binary && ! -L $binary ]] || return 1
    chmod 0755 "$binary" || return 1
    [[ $("$binary" --version) == "btun-server 1.0.44-checkuser-lab1" ]] || {
        echo 'Binário BTUN incompatível; nenhum serviço foi modificado.' >&2; return 1;
    }
    if ! getent group lumex-checkuser >/dev/null; then groupadd --system lumex-checkuser || return 1; fi
    gid=$(getent group lumex-checkuser | cut -d: -f3)
    [[ $gid =~ ^[1-9][0-9]*$ && $gid -lt 1000 ]] || return 1
    [[ -z $(getent group lumex-checkuser | cut -d: -f4) ]] || { echo 'O grupo dedicado não pode ter membros adicionais.' >&2; return 1; }
    if ! id lumex-checkuser >/dev/null 2>&1; then
        useradd --system --no-create-home --gid lumex-checkuser --shell /usr/sbin/nologin lumex-checkuser || return 1
    fi
    uid=$(id -u lumex-checkuser) || return 1
    [[ $uid =~ ^[1-9][0-9]*$ && $uid -lt 1000 && $(id -G lumex-checkuser) == "$gid" ]] || return 1
    [[ $(getent passwd lumex-checkuser | cut -d: -f7) == /usr/sbin/nologin ]] || return 1
    [[ -z $(getent passwd | awk -F: -v gid="$gid" '$4==gid && $1!="lumex-checkuser" {print $1}') ]] || return 1

    vps_lxproto_commit_install "$binary" "$src" "$gid" "$work" "$(btun_stack_unit_path core)" || return 1
    echo 'Instalação concluída, API desligada. Nenhum serviço reiniciado.'
    echo 'Inicie os perfis pelo BTUN Completo e ative a API por [02].'
    echo 'Configure manualmente o HTTPS na 2053; use nginx-checkuser-2053.conf ou nginx-location.conf.'
    echo "Modelos: $VPS_LXPROTO_LIB. Não exponha 18443."
)

vps_lxproto_menu() {
    local VMT_SCREEN=lxproto-checkuser VMT_SUBMENU=1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local choice archive name hours answer
    # Avoid secrets appearing in an administrator's xtrace or menu output.
    while :; do
        [[ ! -t 1 ]] || clear
        vmt_init; vmt_submenu_open; vmt_submenu_title 'CHECKUSER LXPROTO · BHTTP / XHTTP'
        vmt_submenu_info "$(vps_lxproto_status)"
        vmt_submenu_info 'HTTPS :2053 via proxy · backend 127.0.0.1:18443'
        vmt_group 'GERENCIAMENTO' 1 'INSTALAR COM PACOTE LOCAL' 2 'ATIVAR / DESATIVAR API' \
            3 'EMITIR TOKEN DE CLIENTE' 4 'REVOGAR TOKEN'
        vmt_group 'NAVEGAÇÃO' 0 'VOLTAR AO CHECKUSER LUMEX'
        vmt_prompt; IFS= read -r choice || return 0
        vmt_after_box_input; vmt_normalize_choice choice
        case $choice in
            0) return 0 ;;
            1)
                vps_ssh_form_start 'INSTALAR CHECKUSER LXPROTO'
                vps_ssh_ask archive 'Caminho do pacote CheckUser-LXPROTO-Servidor.zip:' || return 0
                vps_lxproto_install "$archive" || echo 'Instalação não concluída.'
                ;;
            2)
                vps_ssh_form_start 'ALTERAR ESTADO DA API LXPROTO'
                vps_ssh_ask answer 'Confirma? [s/N]:' || return 0
                [[ $answer == [sS] ]] || continue
                vps_lxproto_toggle && vps_lxproto_status || echo 'Não foi possível mudar o estado da API.'
                ;;
            3|4)
                vps_ssh_form_start 'TOKEN DE CLIENTE · LXPROTO'
                vps_ssh_ask name 'Conta gerenciada no VPS-MANAGER:' || return 0
                if [[ $choice == 3 ]]; then
                    vps_ssh_ask hours 'Validade de 1 a 24 horas [12]:' || return 0
                    vps_ssh_ask answer 'Emitir e invalidar eventual token anterior? [s/N]:' || return 0
                    [[ $answer == [sS] ]] || continue
                    echo 'Não compartilhe o token em canais públicos ou no painel.'
                    vps_lxproto_token issue "$name" "${hours:-12}" || echo 'Emissão não concluída.'
                else
                    vps_ssh_ask answer 'Revogar o token dessa conta? [s/N]:' || return 0
                    [[ $answer == [sS] ]] || continue
                    vps_lxproto_token revoke "$name" && echo 'Token revogado.' || echo 'Revogação não concluída.'
                fi
                ;;
            *) continue ;;
        esac
        vps_ssh_pause
    done
}
