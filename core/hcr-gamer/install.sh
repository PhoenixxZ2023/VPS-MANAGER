#!/usr/bin/env bash
# VPS-MANAGER: HCR GAMER, executável original com acesso local.
hcr_gamer_unit() {
    local port="${1:-18882}"
    hcr_gamer_validate_port "$port" || return 1
    local -a cap_rules=(-e '/^# LOW_PORT_CAPS$/c CapabilityBoundingSet=')
    if (( port < 1024 )); then
        cap_rules=(-e '/^# LOW_PORT_CAPS$/i AmbientCapabilities=CAP_NET_BIND_SERVICE'
                   -e '/^# LOW_PORT_CAPS$/c CapabilityBoundingSet=CAP_NET_BIND_SERVICE')
    fi
    sed -e "s/:18882 /:$port /" "${cap_rules[@]}" <<'UNIT'
[Unit]
Description=HCR GAMER (acesso local)
After=network.target

[Service]
Type=simple
ExecStart=/etc/vps-manager/hcr-gamer/hcr-gamer --listen 127.0.0.1:18882 --target 127.0.0.1:22 --transport plain
DynamicUser=yes
NoNewPrivileges=yes
# LOW_PORT_CAPS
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


hcr_gamer_validate_port() {
    [[ $1 =~ ^[1-9][0-9]{1,4}$ ]] && (( $1 >= 80 && $1 <= 65535 ))
}

hcr_gamer_port_free() {
    local port="$1" listeners
    hcr_gamer_validate_port "$port" || return 1
    if ! listeners=$(ss -H -ltnp "sport = :$port"); then
        echo 'NÃO FOI POSSÍVEL CONFERIR A PORTA. VERIFIQUE SE IPROUTE2 ESTÁ INSTALADO.' >&2
        return 1
    fi
    if [[ -n $listeners ]]; then
        printf 'PORTA %s JÁ ESTÁ EM USO. ESCOLHA OUTRA PORTA.\n%s\n' "$port" "$listeners" >&2
        return 1
    fi
}

hcr_gamer_managed_port() {
    local unit=/etc/systemd/system/hcr-gamer.service port
    [[ -f $unit && ! -L $unit ]] || return 1
    port=$(sed -nE 's@^ExecStart=/etc/vps-manager/hcr-gamer/hcr-gamer --listen 127[.]0[.]0[.]1:([0-9]+) --target 127[.]0[.]0[.]1:22 --transport plain$@\1@p' "$unit")
    hcr_gamer_validate_port "$port" || return 1
    if ! cmp -s -- "$unit" <(hcr_gamer_unit "$port"); then
        return 1
    fi
    printf '%s\n' "$port"
}

hcr_gamer_change_port() (
    local unit=/etc/systemd/system/hcr-gamer.service current port="$1" tmp backup active=false
    (( EUID == 0 )) || return 1
    current=$(hcr_gamer_managed_port) || { echo 'UNIDADE AUSENTE OU MODIFICADA.' >&2; return 1; }
    hcr_gamer_validate_port "$port" || { echo 'USE UMA PORTA DE 80 A 65535.' >&2; return 1; }
    [[ $port != "$current" ]] || { echo 'PORTA JÁ CONFIGURADA.'; return 0; }
    hcr_gamer_port_free "$port" || return 1
    if systemctl is-active --quiet hcr-gamer.service; then active=true; fi
    tmp=$(mktemp -d /etc/systemd/system/.hcr-gamer.XXXXXX) || return 1
    trap 'rm -f -- "$tmp/old" "$tmp/new"; rmdir -- "$tmp"' EXIT
    backup="$tmp/old"
    cp -- "$unit" "$backup" && hcr_gamer_unit "$port" > "$tmp/new" &&
        chmod 0644 "$tmp/new" && mv -T -- "$tmp/new" "$unit" || return 1
    if ! systemctl daemon-reload || { "$active" && ! systemctl restart hcr-gamer.service; }; then
        if mv -T -- "$backup" "$unit" && systemctl daemon-reload && { ! "$active" || systemctl start hcr-gamer.service; }; then
            echo 'NÃO FOI POSSÍVEL MUDAR A PORTA. CONFIGURAÇÃO ANTERIOR RESTAURADA.' >&2
        else
            echo 'FALHA AO RESTAURAR O SERVIÇO. VERIFIQUE O STATUS.' >&2
        fi
        return 1
    fi
    printf 'PORTA LOCAL CONFIGURADA: 127.0.0.1:%s\n' "$port"
)

hcr_gamer_uninstall() {
    local unit=/etc/systemd/system/hcr-gamer.service dest=/etc/vps-manager/hcr-gamer answer
    (( EUID == 0 )) || return 1
    hcr_gamer_managed_port >/dev/null || { echo 'UNIDADE AUSENTE OU MODIFICADA. NADA FOI REMOVIDO.' >&2; return 1; }
    [[ ! -L $dest && ! -L $dest/hcr-gamer ]] || return 1
    IFS= read -r -p 'DESINSTALAR O HCR GAMER? [s/N]: ' answer || answer=''
    [[ $answer == [sS] ]] || { echo 'DESINSTALAÇÃO CANCELADA.'; return 0; }
    systemctl disable --now hcr-gamer.service || return 1
    rm -- "$unit" || return 1
    rm -f -- "$dest/hcr-gamer" || return 1
    rmdir -- "$dest" 2>/dev/null || :
    systemctl daemon-reload || return 1
    echo 'HCR GAMER DESINSTALADO; OS OUTROS SERVIÇOS NÃO FORAM ALTERADOS.'
}

hcr_gamer_install() (
    set -o pipefail
    local dest=/etc/vps-manager/hcr-gamer
    local unit=/etc/systemd/system/hcr-gamer.service
    local source="${1:-}" port="${2:-18882}" tmp unit_tmp='' arch binhash matched
    local ziphash=225435193f5677d6a99f444690dee4837d4b537a41227f20342eb16ffc9b75d3
    local url=https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/hcr-gamer-server
    local url_fallback=https://raw.githubusercontent.com/decodezsniff-art/hcr-New-Game/6f189870e6bb316607eca25bd49a970eadc3dc8a/bin/hcr-server
    hcr_gamer_validate_port "$port" || { echo 'USE UMA PORTA DE 80 A 65535.' >&2; return 1; }
    if (( EUID != 0 )) || [[ ! -d /run/systemd/system ]]; then
        echo 'EXECUTE COMO ROOT EM UM SISTEMA COM SYSTEMD ATIVO.' >&2; return 1
    fi
    case "$(uname -m)" in
        x86_64) arch=amd64; binhash=68a66ed49750965680315a60ce05260cdbb77c2b86b3a80938844cb4855fa085 ;;
        *) echo 'O PACOTE ORIGINAL OFERECE APENAS BINÁRIO LINUX AMD64.' >&2; return 1 ;;
    esac
    local member="hcr-New-Game-main/bin/hcr-server"
    if [[ -e $unit || -L $unit ]]; then
        echo 'A UNIDADE HCR GAMER JÁ EXISTE. NADA FOI SOBRESCRITO.' >&2; return 1
    fi
    if [[ "$(systemctl show -p LoadState --value hcr-gamer.service)" != not-found ]]; then
        echo 'O NOME HCR-TURBO.SERVICE JÁ ESTÁ EM USO.' >&2; return 1
    fi
    hcr_gamer_port_free "$port" || return 1
    if [[ -f $dest/hcr-gamer && ! -L $dest && ! -L $dest/hcr-gamer ]] &&
       printf '%s  %s\n' "$binhash" "$dest/hcr-gamer" | sha256sum --status -c -; then
        matched=true
    elif [[ -e $dest || -L $dest ]]; then
        echo 'DIRETÓRIO JÁ EXISTE COM ARQUIVOS NÃO VERIFICADOS.' >&2; return 1
    else
        matched=false
    fi
    tmp=$(mktemp -d) || return 1
    trap '[[ -z $unit_tmp ]] || rm -f -- "$unit_tmp"; rm -f -- "$tmp/pacote.zip" "$tmp/hcr-gamer"; rmdir -- "$tmp"' EXIT
    if ! "$matched"; then
        if [[ -n $source ]]; then
            [[ -f $source ]] && cp -- "$source" "$tmp/pacote.zip" || return 1
            if ! printf '%s  %s\n' "$ziphash" "$tmp/pacote.zip" | sha256sum --status -c -; then
                echo 'O SHA-256 DO ZIP NÃO CONFERE.' >&2; return 1
            fi
            unzip -p "$tmp/pacote.zip" "$member" > "$tmp/hcr-gamer" || return 1
        else
            printf 'BAIXANDO O BINÁRIO ORIGINAL DO HCR GAMER (%s)...\n' "$arch"
            curl -fsSL --proto '=https' --max-time 90 --retry 1 --max-filesize 6000000 -o "$tmp/hcr-gamer" "$url" ||
            curl -fsSL --proto '=https' --max-time 90 --retry 1 --max-filesize 6000000 -o "$tmp/hcr-gamer" "$url_fallback" || return 1
        fi
        printf '%s  %s\n' "$binhash" "$tmp/hcr-gamer" | sha256sum --status -c - || { echo "O SHA-256 DO BINÁRIO NÃO CONFERE." >&2; return 1; }
        mkdir -m0755 -- "$dest" || return 1
        if ! install -m 0755 -- "$tmp/hcr-gamer" "$dest/hcr-gamer"; then
            rm -f -- "$dest/hcr-gamer"
            rmdir -- "$dest"
            return 1
        fi
    fi
    unit_tmp=$(mktemp /etc/systemd/system/.hcr-gamer.XXXXXX) || return 1
    hcr_gamer_unit "$port" > "$unit_tmp" && chmod 0644 -- "$unit_tmp" && ln -- "$unit_tmp" "$unit" || return 1
    if ! systemctl daemon-reload; then
        rm -f -- "$unit"
        echo 'UNIDADE NÃO REGISTRADA; O BINÁRIO VERIFICADO FOI PRESERVADO.' >&2
        return 1
    fi
    printf 'BINÁRIO ORIGINAL DO HCR GAMER (%s) INSTALADO.\n' "$arch"
    echo 'INSTALADO. O SERVIÇO NÃO FOI INICIADO NEM HABILITADO.'
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    if [[ ${1:-} == --help || ${1:-} == -h ]]; then
        echo 'Uso: sudo bash install.sh [ZIP_LOCAL_OU_VAZIO] [PORTA_LOCAL]'
        exit 0
    fi
    (( $# <= 2 )) || { echo 'Até dois argumentos são aceitos.' >&2; exit 2; }
    hcr_gamer_install "${1:-}" "${2:-18882}"
fi
