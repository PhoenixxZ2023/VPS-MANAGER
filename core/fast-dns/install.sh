#!/usr/bin/env bash
# FAST DNS: utiliza o slowdns Linux amd64 do ZIP fornecido pelo administrador.
set -u -o pipefail
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
umask 077
sd_dir=/etc/vps-manager/fast-dns
sd_service=vps-manager-fast-dns.service
sd_unit=/etc/systemd/system/$sd_service
sd_digest=a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d
sd_error() { printf '\nERRO: %s\n' "$*" >&2; return 1; }
sd_domain_valid() {
    local domain=$1 part
    local -a labels
    [[ ${#domain} -le 253 && $domain != .* && $domain != *. && $domain != *..* && $domain == *.* && $domain =~ ^[A-Za-z0-9.-]+$ ]] || return 1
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
Description=VPS-MANAGER FAST DNS (DNSTT)
After=network.target ssh.service sshd.service
Type=exec
DynamicUser=yes
LoadCredential=server.key:$sd_dir/server.key
ExecStart=$sd_dir/slowdns -udp $addr:53 -privkey-file %d/server.key $domain 127.0.0.1:22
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
UNIT
}
sd_digest_ok() {
    local got
    got=$(sha256sum < "$1") && [[ ${got%% *} == "$sd_digest" ]]
}

sd_extract() {
    # Extrai só uma entrada conhecida, sem executar ou copiar scripts do ZIP.
    unzip -p "$1" slowdn-main/slowdns | head -c 1573713 > "$2" || return 1
    [[ $(wc -c < "$2") -eq 1573712 ]] && sd_digest_ok "$2"
}

sd_gen_keys() {
    local stage=$1
    # O executável recebido nunca roda como root, nem na geração das chaves.
    systemd-run --quiet --wait --pipe --collect \
        -p DynamicUser=yes -p PrivateNetwork=yes -p PrivateTmp=yes \
        -p PrivateDevices=yes -p ProtectSystem=strict -p ProtectHome=yes \
        -p NoNewPrivileges=yes -p CapabilityBoundingSet= -p RuntimeMaxSec=20s \
        -p MemoryMax=128M -p TasksMax=32 /bin/bash -ceu '
            umask 077
            "$1" -gen-key -privkey-file /tmp/server.key -pubkey-file /tmp/server.pub >/dev/null 2>&1
            for f in /tmp/server.key /tmp/server.pub; do
                [[ -f "$f" && ! -L "$f" ]] || exit 1
                v=$(head -c 67 "$f")
                [[ "$v" =~ ^[a-fA-F0-9]{64}$ ]] || exit 1
                printf "%s\n" "$v"
            done
        ' bash "$stage/slowdns" </dev/null | head -c 132 > "$stage/.keypair" || return 1
    local priv pub extra
    { IFS= read -r priv && IFS= read -r pub && ! IFS= read -r extra; } < "$stage/.keypair" || return 1
    [[ $priv =~ ^[a-fA-F0-9]{64}$ && $pub =~ ^[a-fA-F0-9]{64}$ ]] || return 1
    printf '%s\n' "$priv" > "$stage/server.key" &&
        printf '%s\n' "$pub" > "$stage/server.pub" &&
        rm -f -- "$stage/.keypair"
}
sd_prepare() (
    local domain addr stage unit_tmp tool zip
    [[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] ||
        { sd_error "O slowdns deste ZIP exige Linux amd64 (x86_64)."; return 1; }
    [[ ! -e $sd_dir && ! -L $sd_dir && ! -e $sd_unit && ! -L $sd_unit ]] ||
        { sd_error "FAST DNS já instalado. Nenhuma chave foi substituída."; return 1; }
    for tool in unzip sha256sum systemd-run systemd-analyze; do
        command -v "$tool" >/dev/null || { sd_error "Dependência ausente: $tool."; return 1; }
    done
    IFS= read -r -p "Caminho absoluto do slowdn-main.zip: " zip || return 1
    [[ $zip == /* && -f $zip && -r $zip ]] || { sd_error "Informe um ZIP local válido."; return 1; }
    read -r -p "Subdomínio delegado ao túnel (ex.: dns.seudominio.com): " domain || return 1
    domain=${domain%.}
    sd_domain_valid "$domain" || { sd_error "Subdomínio inválido."; return 1; }
    read -r -p "IPv4 de escuta na VPS [0.0.0.0]: " addr || return 1
    addr=${addr:-0.0.0.0}
    sd_bind_valid "$addr" || { sd_error "IPv4 não pertence a uma interface local."; return 1; }
    sd_port_free "$addr" && sd_ssh_ready || return 1

    stage=$(mktemp -d /etc/vps-manager/.fast-dns.XXXXXX) || return 1
    unit_tmp=
    trap 'rm -rf -- "$stage"; [[ -z $unit_tmp ]] || rm -f -- "$unit_tmp"' EXIT
    sd_extract "$zip" "$stage/slowdns" ||
        { sd_error "O ZIP não contém o binário slowdns esperado ou o SHA-256 não confere."; return 1; }
    chmod 0755 "$stage" "$stage/slowdns" || return 1
    sd_gen_keys "$stage" &&
        chmod 0600 "$stage/server.key" "$stage/server.pub" &&
        printf '%s\n' "$domain" > "$stage/domain" &&
        printf '%s\n' "$addr" > "$stage/listen" ||
        { sd_error "Não consegui criar as chaves."; return 1; }

    # Não troca chaves de nenhuma instalação anterior nem altera a resolução DNS.
    unit_tmp=$(mktemp /etc/systemd/system/.fast-dns.XXXXXX) || return 1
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
    local addr pid sockets attempt
    [[ -f $sd_unit && -x $sd_dir/slowdns ]] || { sd_error "Prepare o serviço pela opção 01."; return 1; }
    sd_digest_ok "$sd_dir/slowdns" || { sd_error "SHA-256 inválido para o binário instalado."; return 1; }
    if systemctl is-active --quiet "$sd_service"; then printf 'O serviço já está ativo.\n'; return 0; fi
    [[ -r $sd_dir/listen ]] || { sd_error "Configuração de escuta ausente."; return 1; }
    addr=$(< "$sd_dir/listen")
    sd_bind_valid "$addr" || { sd_error "IPv4 configurado não está disponível."; return 1; }
    sd_port_free "$addr" && sd_ssh_ready || return 1
    systemctl start "$sd_service" ||
        { sd_error "O serviço não iniciou. Consulte os logs na opção 05."; return 1; }
    for ((attempt=0; attempt<25; attempt++)); do
        pid=$(systemctl show -p MainPID --value "$sd_service") || break
        sockets=$(ss -H -lunp 'sport = :53') || break
        if [[ $pid =~ ^[1-9][0-9]*$ && $sockets == *"pid=$pid,"* ]] && systemctl is-active --quiet "$sd_service"; then
            printf 'Serviço ativo e escutando em UDP 53. Nenhuma regra de firewall foi alterada.\n'
            return 0
        fi
        sleep 0.2
    done
    systemctl stop "$sd_service" || :
    sd_error "Não confirmei a escuta. Consulte os logs na opção 05."
}

sd_data() {
    [[ -r $sd_dir/domain && -r $sd_dir/server.pub ]] || { sd_error "Serviço gerenciado ainda não instalado."; return 1; }
    printf '\nSubdomínio DNSTT: %s\n' "$(< "$sd_dir/domain")"
    printf 'Chave pública DNSTT: %s\n' "$(< "$sd_dir/server.pub")"
    printf 'Escuta: %s UDP 53 → OpenSSH local TCP 22\n' "$(< "$sd_dir/listen")"
}
