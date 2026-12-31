#!/bin/bash
# SlowDNS: módulo DNSTT para encaminhar somente ao OpenSSH local.
set -u
PATH=/usr/local/go/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
umask 077
sd_dir=/etc/vps-manager/slowdns-managed
sd_service=vps-manager-slowdns.service
sd_unit=/etc/systemd/system/$sd_service
sd_variant=official
sd_title='SLOWDNS / DNSTT'
sd_description='VPS-MANAGER SlowDNS (DNSTT)'
sd_binary=dnstt-server
sd_mtu=' -mtu 1232'
sd_newslow_revision=22871a933ebea6d0204b14016b5c24680780434f
sd_newslow_digest=4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7
sd_release=20260501
sd_go_version=1.27.5
sd_digest=a7b21d3d787570d9127643e360e150d2da7b33aa8039d0546a04dcfe8ee1864f

sd_error() { printf '\nERRO: %s\n' "$*" >&2; return 1; }

sd_domain_valid() {
    local domain=$1 part
    local -a labels
    [[ ${#domain} -le 253 && $domain != *. && $domain == *.* && $domain =~ ^[A-Za-z0-9.-]+$ ]] || return 1
    IFS=. read -ra labels <<< "$domain"
    for part in "${labels[@]}"; do
        [[ $part =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]] || return 1
    done
}

sd_bind_valid() {
    local addr=$1 addresses
    [[ $addr == 0.0.0.0 ]] && return 0
    [[ $addr =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    addresses=$(ip -o -4 addr show) || return 1
    awk -v addr="$addr" '{split($4,oct,"/"); if (oct[1]==addr) ok=1} END{exit !ok}' <<< "$addresses"
}

sd_port_free() {
    local addr=$1 sockets conflicts
    sockets=$(ss -H -uan 'sport = :53') || { sd_error "Não consegui consultar a UDP 53."; return 1; }
    # Para bind específico, um resolvedor apenas em 127.0.0.53 não conflita.
    conflicts=$(awk -v addr="$addr" 'NF {
        local_addr=$4; sub(/%[^:]+:/, ":", local_addr)
        if (addr=="0.0.0.0" || local_addr==addr":53" || local_addr=="0.0.0.0:53" ||
            local_addr=="*:53" || local_addr=="[::]:53" || local_addr=="[::ffff:"addr"]:53") print
    }' <<< "$sockets")
    [[ -z $conflicts ]] || {
        printf '%s\n' "$conflicts" >&2
        sd_error "UDP 53 ocupada em $addr. Nenhum serviço DNS foi interrompido."
        return 1
    }
}

sd_ssh_ready() {
    # Um SSH funcional continua exigindo suas próprias credenciais.
    timeout 3 bash -c '
        exec 3<>/dev/tcp/127.0.0.1/22 || exit 1
        IFS= read -r line <&3 && [[ $line == SSH-2.0-* ]]
    ' 2>/dev/null || sd_error "Não encontrei OpenSSH respondendo em 127.0.0.1:22."
}

sd_generate_unit() {
    local domain=$1 addr=$2
    cat <<UNIT
[Unit]
Description=$sd_description
After=network.target ssh.service sshd.service

[Service]
Type=exec
DynamicUser=yes
LoadCredential=server.key:$sd_dir/server.key
ExecStart=$sd_dir/$sd_binary -udp $addr:53 -privkey-file "\${CREDENTIALS_DIRECTORY}/server.key"$sd_mtu $domain 127.0.0.1:22
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6

[Install]
WantedBy=multi-user.target
UNIT
}

sd_fetch() {
    curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 180 -o "$1" "$2" &&
        [[ -s $1 ]] && printf '%s  %s\n' "$3" "$1" | sha256sum --status -c -
}

sd_select_go() {
    local scratch=$1 arch digest archive
    if [[ $(GOENV=off GOTOOLCHAIN=local go env GOVERSION 2>/dev/null) =~ ^go([2-9][0-9]*\.|1\.(2[1-9]|[3-9][0-9]|[1-9][0-9]{2,})(\.|$)) ]]; then
        sd_go=$(command -v go)
        return
    fi
    case "$(uname -m)" in
        x86_64) arch=amd64; digest=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91 ;;
        aarch64|arm64) arch=arm64; digest=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb ;;
        *) sd_error 'Use Go 1.21 ou superior nessa arquitetura.'; return 1 ;;
    esac
    archive=go$sd_go_version.linux-$arch.tar.gz
    printf 'Baixando Go %s temporário, sem instalação no sistema...\n' "$sd_go_version"
    sd_fetch "$scratch/go.tgz" "https://dl.google.com/go/$archive" "$digest" &&
        tar -xzf "$scratch/go.tgz" -C "$scratch" ||
        { sd_error 'Falha ao baixar ou validar o compilador Go.'; return 1; }
    sd_go=$scratch/go/bin/go
    [[ -x $sd_go ]]
}

sd_generate_keys() {
    local scratch=$1 stage=$2
    if [[ $sd_variant != newslow ]]; then
        "$stage/$sd_binary" -gen-key -privkey-file "$stage/server.key" -pubkey-file "$stage/server.pub"
        return
    fi

    # Rode o gerador do binário de terceiros sem privilégios e sem acesso a dados do serviço.
    chmod 0711 "$scratch" &&
        install -m 0755 "$stage/$sd_binary" "$scratch/newslow" &&
        install -d -o nobody -m 0700 "$scratch/keys" &&
        timeout 15 runuser -u nobody -- setpriv --no-new-privs -- "$scratch/newslow" \
            -gen-key -privkey-file "$scratch/keys/server.key" -pubkey-file "$scratch/keys/server.pub" &&
        # Não leia arquivos por links criados pelo processo.
        [[ -f $scratch/keys/server.key && ! -L $scratch/keys/server.key &&
           -f $scratch/keys/server.pub && ! -L $scratch/keys/server.pub ]] &&
        [[ $(stat -c '%u:%h' "$scratch/keys/server.key") == "$(id -u nobody):1" &&
           $(stat -c '%u:%h' "$scratch/keys/server.pub") == "$(id -u nobody):1" ]] &&
        install -m 0600 "$scratch/keys/server.key" "$stage/server.key" &&
        install -m 0600 "$scratch/keys/server.pub" "$stage/server.pub"
}

sd_prepare() (
    local domain addr scratch stage unit_tmp tool sd_go
    [[ ! -e $sd_dir && ! -L $sd_dir && ! -e $sd_unit && ! -L $sd_unit ]] ||
        { sd_error "Módulo já preparado. Configuração e chaves não foram sobrescritas."; return 1; }
    local -a deps=(curl sha256sum systemd-analyze)
    if [[ $sd_variant == newslow ]]; then
        [[ $(uname -m) == x86_64 ]] || { sd_error "New-Slow está disponível apenas para Linux x86-64."; return 1; }
        deps+=(setpriv runuser)
        id nobody >/dev/null 2>&1 || { sd_error "Conta local nobody ausente."; return 1; }
    else
        deps+=(unzip tar)
    fi
    for tool in "${deps[@]}"; do
        command -v "$tool" >/dev/null || { sd_error "Dependência ausente: $tool."; return 1; }
    done
    read -r -p "Subdomínio delegado ao túnel (ex.: dns.seudominio.com): " domain || return 1
    domain=${domain%.}
    sd_domain_valid "$domain" || { sd_error "Subdomínio inválido."; return 1; }

    read -r -p "IPv4 de escuta na VPS [0.0.0.0]: " addr || return 1
    addr=${addr:-0.0.0.0}
    sd_bind_valid "$addr" || { sd_error "IPv4 não pertence a uma interface local."; return 1; }
    sd_port_free "$addr" && sd_ssh_ready || return 1

    scratch=$(mktemp -d) || return 1
    stage=$(mktemp -d /etc/vps-manager/.slowdns.XXXXXX) || { rm -rf -- "$scratch"; return 1; }
    unit_tmp=
    trap 'rm -rf -- "$scratch" "$stage"; [[ -z $unit_tmp ]] || rm -f -- "$unit_tmp"' EXIT
    if [[ $sd_variant == newslow ]]; then
        printf 'Baixando New-Slow do repositório de origem e verificando SHA-256...\n'
        sd_fetch "$stage/$sd_binary" "https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/new-slow-slowdns" "$sd_newslow_digest" ||
        sd_fetch "$stage/$sd_binary" "https://raw.githubusercontent.com/decodezsniff-art/New-Slow/$sd_newslow_revision/slowdns" "$sd_newslow_digest" ||
            { sd_error "Falha ao baixar ou verificar o New-Slow."; return 1; }
    else
        printf 'Verificando e compilando DNSTT oficial %s...\n' "$sd_release"
        sd_fetch "$scratch/source.zip" "https://www.bamsoftware.com/software/dnstt/dnstt-$sd_release.zip" "$sd_digest" &&
            unzip -q "$scratch/source.zip" -d "$scratch" ||
            { sd_error "Falha ao baixar ou validar o código-fonte do DNSTT."; return 1; }
        sd_select_go "$scratch" || return 1
        (
            cd "$scratch/dnstt-$sd_release" || exit 1
            export GOENV=off GOTOOLCHAIN=local GOWORK=off CGO_ENABLED=0 GOFLAGS= GOPRIVATE= GONOSUMDB= GONOPROXY=
            export GOSUMDB=sum.golang.org GOPROXY=https://proxy.golang.org
            export GOPATH="$scratch/gopath" GOCACHE="$scratch/gocache"
            "$sd_go" build -mod=readonly -buildvcs=false -trimpath -o "$stage/dnstt-server" ./dnstt-server
        ) || { sd_error "A compilação falhou. Nada foi instalado."; return 1; }
    fi
    [[ -s $stage/$sd_binary ]] && chmod 0755 "$stage" "$stage/$sd_binary" ||
        { sd_error "Arquivo executável ausente."; return 1; }
    sd_generate_keys "$scratch" "$stage" &&
        [[ -s $stage/server.key ]] &&
        grep -Eq '^[0-9a-fA-F]{64}$' "$stage/server.pub" &&
        chmod 0600 "$stage/server.key" "$stage/server.pub" &&
        printf '%s\n' "$domain" > "$stage/domain" &&
        printf '%s\n' "$addr" > "$stage/listen" ||
        { sd_error "Não consegui criar as chaves."; return 1; }

    # Não troca chaves de nenhuma instalação anterior nem altera a resolução DNS.
    unit_tmp=$(mktemp /etc/systemd/system/.slowdns.XXXXXX) || return 1
    sd_generate_unit "$domain" "$addr" > "$unit_tmp" && chmod 0644 "$unit_tmp" || return 1
    mv -T -- "$stage" "$sd_dir" || return 1
    if ! mv -T -- "$unit_tmp" "$sd_unit" ||
        ! systemd-analyze verify "$sd_unit" ||
        ! systemctl daemon-reload; then
        rm -f -- "$sd_unit"
        rm -rf -- "$sd_dir"
        systemctl daemon-reload || :
        sd_error "Não foi possível registrar o serviço. Instalação desfeita."
        return 1
    fi
    printf 'Instalado e parado. Use a opção 02 para iniciar.\n'
    sd_data
)

sd_start() {
    local addr pid sockets attempt started=0
    [[ -f $sd_unit && -x $sd_dir/$sd_binary && -s $sd_dir/$sd_binary && -s $sd_dir/server.key && -s $sd_dir/server.pub ]] || { sd_error "Prepare o serviço pela opção 01."; return 1; }
    [[ -r $sd_dir/listen ]] || { sd_error "Configuração de escuta ausente."; return 1; }
    addr=$(< "$sd_dir/listen")
    sd_bind_valid "$addr" || { sd_error "IPv4 configurado não está disponível."; return 1; }
    if ! systemctl is-active --quiet "$sd_service"; then
        sd_port_free "$addr" && sd_ssh_ready || return 1
        systemctl start "$sd_service" && systemctl is-active --quiet "$sd_service" ||
            { sd_error "O serviço não iniciou. Consulte os logs na opção 05."; return 1; }
        started=1
    fi
    for ((attempt=0; attempt<25; attempt++)); do
        pid=$(systemctl show -p MainPID --value "$sd_service") || break
        sockets=$(ss -H -lunp 'sport = :53') || break
        if [[ $pid =~ ^[1-9][0-9]*$ && $sockets == *"pid=$pid,"* ]] &&
            systemctl is-active --quiet "$sd_service"; then
            printf 'Serviço ativo e escutando em UDP 53. Nenhuma regra de firewall foi alterada.\n'
            return 0
        fi
        sleep 0.2
    done
    if (( started )); then systemctl stop "$sd_service" || :; fi
    sd_error "Não confirmei a escuta. Consulte os logs na opção 05."
}

sd_data() {
    [[ -r $sd_dir/domain && -r $sd_dir/server.pub ]] || { sd_error "Serviço gerenciado ainda não instalado."; return 1; }
    printf '\nSubdomínio do túnel: %s\n' "$(< "$sd_dir/domain")"
    printf 'Chave pública do túnel: %s\n' "$(< "$sd_dir/server.pub")"
    printf 'Escuta: %s UDP 53 → OpenSSH local TCP 22\n' "$(< "$sd_dir/listen")"
}

sd_official_render() {
    local legacy='' status
    if systemctl is-active --quiet vps-slowdns.service; then
        legacy='Serviço legado em uso. Pare-o pelo systemctl antes de trocar; não será parado automaticamente.'
    fi
    status='PARADO OU NÃO INSTALADO'
    if systemctl is-active --quiet "$sd_service"; then status='ATIVO'; fi
    if declare -F vmt_init >/dev/null; then
        if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
        vmt_init
        vmt_submenu_open
        vmt_submenu_title "$sd_title"
        if [[ -n $legacy ]]; then vmt_submenu_info "$legacy"; fi
        vmt_submenu_info "STATUS: $status"
        if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
        vmt_submenu_choice 01 'PREPARAR'
        vmt_submenu_choice 02 'INICIAR'
        vmt_submenu_choice 03 'PARAR'
        vmt_submenu_choice 04 'VER DADOS DO PERFIL'
        vmt_submenu_choice 05 'VER LOGS'
        vmt_submenu_choice 00 'VOLTAR'
        vmt_prompt
    else
        printf '\n%s\n' "$sd_title"
        if [[ -n $legacy ]]; then printf '%s\n' "$legacy"; fi
        printf 'STATUS: %s\n\n[01] PREPARAR\n[02] INICIAR\n[03] PARAR\n[04] VER DADOS DO PERFIL\n[05] VER LOGS\n[00] VOLTAR\nOPÇÃO: ' "$status"
    fi
}

sd_menu() {
    if [[ $sd_variant == newslow ]]; then
        sd_newslow_view
        return
    fi
    local option VMT_SCREEN=slowdns VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    (( EUID == 0 )) || { sd_error "Abra como administrador."; return 1; }
    command -v flock >/dev/null && command -v ss >/dev/null && command -v ip >/dev/null ||
        { sd_error "Dependências ausentes: flock (util-linux) ou ss/ip (iproute2)."; return 1; }
    if [[ $sd_variant == official ]]; then
        exec 9>/run/lock/vps-manager-slowdns.lock && flock -n 9 ||
            { sd_error "Já há outro menu SlowDNS em execução."; return 1; }
    fi
    while :; do
        sd_official_render
        IFS= read -r option || return 0
        if declare -F vmt_after_box_input >/dev/null; then vmt_after_box_input; fi
        case $option in
            1|01) sd_prepare ;;
            2|02) sd_start ;;
            3|03) systemctl stop "$sd_service" ;;
            4|04) sd_data ;;
            5|05) journalctl -u "$sd_service" -n 30 --no-pager ;;
            6|06) printf 'O New-Slow agora fica na opção [23] de Conexões e Protocolos.\n' ;;
            0|00) return 0 ;;
            *) printf 'Opção inválida.\n' ;;
        esac
    done
}
sd_newslow_render() {
    local i status style notice=$1
    local -a labels=('VOLTAR' 'INSTALAR / PREPARAR' 'INICIAR' 'PARAR'
        'VER DADOS DO PERFIL' 'VER LOGS' 'REINICIAR' 'VER SHA-256 DO BINÁRIO'
        'VER PACOTE EM PORTUGUÊS')
    vmt_init
    vmt_submenu_open
    vmt_submenu_title "$sd_title"
    status='NÃO INSTALADO' style=$VMT_D
    if systemctl is-active --quiet "$sd_service"; then
        status='ATIVO' style=$VMT_OK
    elif [[ -f $sd_unit ]]; then
        status='PARADO' style=$VMT_WARN
    fi
    if (( VMT_FRAME_WIDTH > 0 )); then
        vmt_submenu_row "STATUS: $status" '' "$style"
        vmt_box_border ┣ ┫
    else
        printf ' STATUS: %s%s%s\n' "$style" "$status" "$VMT_RESET"
    fi
    for i in 1 2 3 4 5 6 7 8 0; do
        vmt_submenu_choice "0$i" "${labels[i]}"
    done
    if [[ -n $notice ]]; then vmt_submenu_info "$notice"; fi
    vmt_prompt
}

sd_newslow_view() {
    local VMT_SCREEN=newslow VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local op notice=''
    (( EUID == 0 )) || { sd_error "Abra como administrador."; return 1; }
    command -v flock >/dev/null && command -v ss >/dev/null && command -v ip >/dev/null ||
        { sd_error "Dependências ausentes: flock (util-linux) ou ss/ip (iproute2)."; return 1; }
    exec 9>/run/lock/vps-manager-slowdns.lock && flock -n 9 ||
        { sd_error "Já há outro menu SlowDNS em execução."; return 1; }
    while :; do
        if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
        sd_newslow_render "$notice"
        IFS= read -r op || return 0
        vmt_after_box_input
        notice=''
        case "$op" in
            1|01) sd_prepare ;;
            2|02) sd_start ;;
            3|03) systemctl stop "$sd_service" ;;
            4|04) sd_data ;;
            5|05) journalctl -u "$sd_service" -n 80 --no-pager ;;
            6|06)
                if systemctl is-active --quiet "$sd_service"; then
                    sd_ssh_ready && systemctl stop "$sd_service" && sd_start
                else
                    sd_start
                fi ;;
            7|07)
                if [[ -s $sd_dir/$sd_binary ]]; then sha256sum "$sd_dir/$sd_binary"
                else sd_error "Prepare o serviço pela opção 01."; fi ;;
            8|08)
                printf '%s\n' 'Binário x86-64 original e scripts em português:' \
                    'https://github.com/PhoenixxZ2023/VPS-MANAGER/tree/main/vendor/new-slow' \
                    'Para instalar pelo VPS-MANAGER, use a opção [01].' ;;
            0|00) return 0 ;;
            *) notice='Opção inválida.'; continue ;;
        esac
        if [[ -t 0 && -t 1 ]]; then
            IFS= read -r -p 'Pressione Enter para voltar ao New-Slow...' || return 0
        fi
    done
}

sd_newslow_menu() (
    sd_variant=newslow
    sd_title='NEW-SLOW / HTTP CUSTOM'
    sd_description='VPS-MANAGER New-Slow (HTTP Custom)'
    sd_binary=newslow
    sd_mtu=
    sd_dir=/etc/vps-manager/newslow-managed
    sd_service=vps-manager-newslow.service
    sd_unit=/etc/systemd/system/$sd_service
    if ! declare -F vmt_init >/dev/null; then
        source "${BASH_SOURCE[0]%/*}/menu_theme.sh" || return 1
    fi
    sd_menu
)
if [[ ${1:-} == --newslow ]]; then
    sd_newslow_menu
elif [[ ${BASH_SOURCE[0]} == "$0" || ${1:-} == --menu ]]; then
    sd_menu
fi
