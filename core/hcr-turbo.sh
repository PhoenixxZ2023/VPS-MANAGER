#!/usr/bin/env bash
# VPS-MANAGER: HCR TURBO 0.1.0 para teste local.
hcr_turbo_unit() {
    local port="${1:-18880}"
    hcr_turbo_validate_port "$port" || return 1
    sed "s/:18880 /:$port /" <<'UNIT'
[Unit]
Description=HCR TURBO (laboratório local)
After=network.target

[Service]
Type=simple
ExecStart=/etc/vps-manager/hcr-turbo-lab/hcr-turbo --listen 127.0.0.1:18880 --target 127.0.0.1:22 --transport plain
DynamicUser=yes
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
IPAddressDeny=any
IPAddressAllow=localhost
Restart=no

[Install]
WantedBy=multi-user.target
UNIT
}


hcr_turbo_validate_port() {
    [[ $1 =~ ^[1-9][0-9]{3,4}$ ]] && (( $1 >= 1024 && $1 <= 65535 ))
}

hcr_turbo_managed_port() {
    local unit=/etc/systemd/system/hcr-turbo.service port
    [[ -f $unit && ! -L $unit ]] || return 1
    port=$(sed -nE 's@^ExecStart=/etc/vps-manager/hcr-turbo-lab/hcr-turbo --listen 127[.]0[.]0[.]1:([0-9]+) --target 127[.]0[.]0[.]1:22 --transport plain$@\1@p' "$unit")
    hcr_turbo_validate_port "$port" && cmp -s -- "$unit" <(hcr_turbo_unit "$port") || return 1
    printf '%s\n' "$port"
}

hcr_turbo_change_port() (
    local unit=/etc/systemd/system/hcr-turbo.service current port="$1" tmp backup active=false
    (( EUID == 0 )) || return 1
    current=$(hcr_turbo_managed_port) || { echo 'UNIDADE AUSENTE OU MODIFICADA.' >&2; return 1; }
    hcr_turbo_validate_port "$port" || { echo 'USE UMA PORTA DE 1024 A 65535.' >&2; return 1; }
    [[ $port != "$current" ]] || { echo 'PORTA JÁ CONFIGURADA.'; return 0; }
    if systemctl is-active --quiet hcr-turbo.service; then active=true; fi
    tmp=$(mktemp -d /etc/systemd/system/.hcr-turbo.XXXXXX) || return 1
    trap 'rm -f -- "$tmp/old" "$tmp/new"; rmdir -- "$tmp"' EXIT
    backup="$tmp/old"
    cp -- "$unit" "$backup" && hcr_turbo_unit "$port" > "$tmp/new" &&
        chmod 0644 "$tmp/new" && mv -T -- "$tmp/new" "$unit" || return 1
    if ! systemctl daemon-reload || { "$active" && ! systemctl restart hcr-turbo.service; }; then
        if mv -T -- "$backup" "$unit" && systemctl daemon-reload && { ! "$active" || systemctl start hcr-turbo.service; }; then
            echo 'NÃO FOI POSSÍVEL MUDAR A PORTA. CONFIGURAÇÃO ANTERIOR RESTAURADA.' >&2
        else
            echo 'FALHA AO RESTAURAR O SERVIÇO. VERIFIQUE O STATUS.' >&2
        fi
        return 1
    fi
    printf 'PORTA LOCAL CONFIGURADA: 127.0.0.1:%s\n' "$port"
)

hcr_turbo_uninstall() {
    local unit=/etc/systemd/system/hcr-turbo.service dest=/etc/vps-manager/hcr-turbo-lab answer
    (( EUID == 0 )) || return 1
    hcr_turbo_managed_port >/dev/null || { echo 'UNIDADE AUSENTE OU MODIFICADA. NADA FOI REMOVIDO.' >&2; return 1; }
    [[ ! -L $dest && ! -L $dest/hcr-turbo ]] || return 1
    IFS= read -r -p 'DIGITE REMOVER PARA DESINSTALAR APENAS O HCR TURBO: ' answer || return 1
    [[ $answer == REMOVER ]] || { echo 'CANCELADO.'; return 0; }
    systemctl disable --now hcr-turbo.service || return 1
    rm -- "$unit" || return 1
    rm -f -- "$dest/hcr-turbo" || return 1
    rmdir -- "$dest" 2>/dev/null || :
    systemctl daemon-reload || return 1
    echo 'HCR TURBO DESINSTALADO; HCR 2.0 NÃO FOI ALTERADO.'
}

hcr_turbo_install() (
    set -o pipefail
    local dest=/etc/vps-manager/hcr-turbo-lab
    local unit=/etc/systemd/system/hcr-turbo.service
    local source="${1:-}" port="${2:-18880}" tmp unit_tmp='' arch binhash matched
    local ziphash=953cebf4d5af138cf258f2021f3577e565c00f51d971f84902f9d271f8955329
    local url=https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/HCR-TURBO-0.1.0-lab-Linux.zip
    local url_fallback=https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/hcr-turbo/HCR-TURBO-0.1.0-lab-Linux.zip
    hcr_turbo_validate_port "$port" || { echo 'USE UMA PORTA DE 1024 A 65535.' >&2; return 1; }
    if (( EUID != 0 )) || [[ ! -d /run/systemd/system ]]; then
        echo 'EXECUTE COMO ROOT EM UM SISTEMA COM SYSTEMD ATIVO.' >&2; return 1
    fi
    case "$(uname -m)" in
        x86_64) arch=amd64; binhash=b4a65015d27e7a11986031f6ca1f4bd7391e2fb629eeda10dad4af3b177fae62 ;;
        aarch64|arm64) arch=arm64; binhash=99d90d156683661d1bc578535b1b05bf7e151b129eaf2a15eca949dd3791c4f7 ;;
        *) echo 'ARQUITETURA NÃO SUPORTADA.' >&2; return 1 ;;
    esac
    if [[ -e $unit || -L $unit ]]; then
        echo 'A UNIDADE HCR TURBO JÁ EXISTE. NADA FOI SOBRESCRITO.' >&2; return 1
    fi
    if [[ "$(systemctl show -p LoadState --value hcr-turbo.service)" != not-found ]]; then
        echo 'O NOME HCR-TURBO.SERVICE JÁ ESTÁ EM USO.' >&2; return 1
    fi
    if [[ -f $dest/hcr-turbo && ! -L $dest && ! -L $dest/hcr-turbo ]] &&
       printf '%s  %s\n' "$binhash" "$dest/hcr-turbo" | sha256sum --status -c -; then
        matched=true
    elif [[ -e $dest || -L $dest ]]; then
        echo 'DIRETÓRIO JÁ EXISTE COM ARQUIVOS NÃO VERIFICADOS.' >&2; return 1
    else
        matched=false
    fi
    tmp=$(mktemp -d) || return 1
    trap '[[ -z $unit_tmp ]] || rm -f -- "$unit_tmp"; rm -f -- "$tmp/pacote.zip" "$tmp/hcr-turbo"; rmdir -- "$tmp"' EXIT
    if ! "$matched"; then
        if [[ -n $source ]]; then
            [[ -f $source ]] && cp -- "$source" "$tmp/pacote.zip" || return 1
        else
            echo 'BAIXANDO HCR TURBO 0.1.0 DO VPS-MANAGER...'
            curl -fsSL --proto '=https' --max-time 90 --retry 1 --max-filesize 6000000 -o "$tmp/pacote.zip" "$url" ||
            curl -fsSL --proto '=https' --max-time 90 --retry 1 --max-filesize 6000000 -o "$tmp/pacote.zip" "$url_fallback" || return 1
        fi
        if ! printf '%s  %s\n' "$ziphash" "$tmp/pacote.zip" | sha256sum --status -c -; then
            echo 'O SHA-256 DO ZIP NÃO CONFERE.' >&2; return 1
        fi
        unzip -p "$tmp/pacote.zip" "HCR-TURBO-Linux/bin/hcr-turbo-linux-$arch" > "$tmp/hcr-turbo" || return 1
        printf '%s  %s\n' "$binhash" "$tmp/hcr-turbo" | sha256sum --status -c - || return 1
        mkdir -m0755 -- "$dest" || return 1
        if ! install -m 0755 -- "$tmp/hcr-turbo" "$dest/hcr-turbo"; then
            rm -f -- "$dest/hcr-turbo"
            rmdir -- "$dest"
            return 1
        fi
    fi
    unit_tmp=$(mktemp /etc/systemd/system/.hcr-turbo.XXXXXX) || return 1
    hcr_turbo_unit "$port" > "$unit_tmp" && chmod 0644 -- "$unit_tmp" && ln -- "$unit_tmp" "$unit" || return 1
    if ! systemctl daemon-reload; then
        rm -f -- "$unit"
        echo 'UNIDADE NÃO REGISTRADA; O BINÁRIO VERIFICADO FOI PRESERVADO.' >&2
        return 1
    fi
    echo 'INSTALADO. O SERVIÇO NÃO FOI INICIADO NEM HABILITADO.'
)

hcr_turbo_manage() {
    hcr_turbo_managed_port >/dev/null || { echo 'UNIDADE AUSENTE OU MODIFICADA.' >&2; return 1; }
    case "$1" in
        start|stop) systemctl "$1" hcr-turbo.service ;;
        status) systemctl status hcr-turbo.service --no-pager ;;
        logs) journalctl -u hcr-turbo.service -n 30 --no-pager ;;
        *) return 2 ;;
    esac
}

hcr_turbo_lab_menu() {
    local choice zip port current
    while true; do
        printf '\033[1mHCR TURBO 0.1.0 • LABORATÓRIO LOCAL\033[0m\n'
        if current=$(hcr_turbo_managed_port); then printf 'PORTA LOCAL: %s\n' "$current"; fi
        printf '%s\n' '1. INSTALAR AUTOMATICAMENTE' '2. INICIAR' '3. PARAR E LIBERAR PORTA' '4. VER STATUS' '5. VER LOGS' '6. INSTALAR VIA ZIP LOCAL' '7. ALTERAR PORTA LOCAL' '8. DESINSTALAR HCR TURBO' '0. VOLTAR'
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        case "$choice" in
            1) IFS= read -r -p 'PORTA LOCAL [18880]: ' port || return 0
               hcr_turbo_install "" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            2) hcr_turbo_manage start || : ;;
            3) hcr_turbo_manage stop || : ;;
            4) hcr_turbo_manage status || : ;;
            5) hcr_turbo_manage logs || : ;;
            6) IFS= read -r -p 'CAMINHO DO ZIP: ' zip || return 0
               [[ -n $zip ]] || continue
               IFS= read -r -p 'PORTA LOCAL [18880]: ' port || return 0
               hcr_turbo_install "$zip" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            7) IFS= read -r -p 'NOVA PORTA LOCAL: ' port || return 0
               hcr_turbo_change_port "$port" || : ;;
            8) hcr_turbo_uninstall || : ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
}
