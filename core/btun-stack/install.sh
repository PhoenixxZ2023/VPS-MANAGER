#!/usr/bin/env bash
# Funções do instalador. Não executa operações ao ser carregado.

btun_stack_paths() {
    bs_dir=/etc/vps-manager/btun-stack
    bs_units=/etc/systemd/system
    bs_pam=/etc/pam.d/vps-manager-btun21
    bs_prefix=vps-btun
    bs_sig='# Gerenciado pelo VPS-MANAGER: BTUN COMPLETO 21'
}
btun_stack_error() { printf 'BTUN: %s\n' "$*" >&2; return 1; }
btun_stack_port() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }

btun_stack_type() {
    case "$1" in
        1|ssh-bhttp) printf 'ssh-bhttp\n';;
        2|ssh-xhttp) printf 'ssh-xhttp\n';;
        3|core) printf 'core\n';;
        4|dt-bhttp) printf 'dt-bhttp\n';;
        5|dt-xhttp) printf 'dt-xhttp\n';;
        *) return 1;;
    esac
}

btun_stack_default_port() {
    case "$1" in
        ssh-bhttp) echo 17080;;
        ssh-xhttp) echo 17443;;
        core) echo 17300;;
        dt-bhttp) echo 80;;
        dt-xhttp) echo 17444;;
        *) return 1;;
    esac
}

btun_stack_unit_path() { printf '%s/%s-%s.service\n' "$bs_units" "$bs_prefix" "$1"; }

btun_stack_owned_unit() {
    local f; f=$(btun_stack_unit_path "$1")
    [[ -f $f && ! -L $f ]] && grep -Fxq -- "$bs_sig" "$f"
}

btun_stack_owned_dir() {
    [[ -d $bs_dir && ! -L $bs_dir && -f $bs_dir/.managed && ! -L $bs_dir/.managed ]] &&
        grep -Fxq -- "$bs_sig" "$bs_dir/.managed"
}

btun_stack_check_port() {
    local port=$1 out f active_file=${2:-}
    btun_stack_port "$port" || { btun_stack_error 'Use uma porta TCP de 1 a 65535.'; return 1; }
    out=$(ss -H -ltn "sport = :$port") || { btun_stack_error 'Não foi possível consultar as portas TCP.'; return 1; }
    [[ -z $out ]] || { btun_stack_error "Porta $port ocupada; nenhum serviço foi alterado."; return 1; }
    for f in "$bs_units/$bs_prefix-"*.service; do
        [[ -f $f && $f != "$active_file" ]] || continue
        if grep -Eq -- "^# listen-port=$port$" "$f"; then
            btun_stack_error "Porta $port reservada em ${f##*/}, mesmo que esteja parado."; return 1
        fi
    done
}

btun_stack_check_tls() {
    local cert=$1 key=$2 pub1 pub2
    local safe='^/[A-Za-z0-9_./-]+$'
    [[ $cert =~ $safe && $key =~ $safe && -f $cert && -f $key ]] ||
      { btun_stack_error 'Informe caminhos absolutos válidos do certificado e da chave TLS.'; return 1; }
    openssl x509 -checkend 0 -noout -in "$cert" >/dev/null ||
      { btun_stack_error 'Certificado inválido ou expira antes do início.'; return 1; }
    pub1=$(openssl x509 -pubkey -noout -in "$cert") || return 1
    pub2=$(openssl pkey -in "$key" -passin pass: -pubout) || return 1
    [[ -n $pub1 && $pub1 == "$pub2" ]] || { btun_stack_error 'Certificado e chave TLS não correspondem.'; return 1; }
}

btun_stack_arch() {
    case "$1" in
        x86_64|amd64) echo amd64;;
        aarch64|arm64) echo arm64;;
        *) btun_stack_error 'Arquitetura não suportada. Use Linux AMD64 ou ARM64.';;
    esac
}

# O SHA esperado é ancorado no módulo validado pelo carregador do menussh.
btun_stack_digest() {
    case "$1/$2" in
        amd64/core) echo fa221b6162a5a272f3ad4b7ea35409e1cc4c8d4f38291c2566b215440f25aad3;;
        amd64/bhttp) echo cb5eff583cae3eae8bccc8ff8ebcb09cd1aef44c5f41d35235bbd046b551f2d4;;
        amd64/xhttp) echo a39d35b13df7b66b3b9c0095cd2f817dfed2b7ad97fa1cd3f01ecca098f48344;;
        arm64/core) echo 88f06c6d2e97d667c259b625f255ff0468c48141122fede1e3a233f729b4f895;;
        arm64/bhttp) echo 4df2f1f0aa8ab3dfcbeaaf1c9912b46ad74002c63e0ed6741ecb38956d9f9290;;
        arm64/xhttp) echo 9d02c75336f88f42021a93f6ddb33b8a767cc7c64f8586369d0bf7465e542fe7;;
        *) return 1;;
    esac
}

btun_stack_verify_binary() {
    local arch=$1 name=$2 path=$3 expected
    expected=$(btun_stack_digest "$arch" "$name") || return 1
    [[ -f $path && ! -L $path ]] &&
        printf '%s  %s\n' "$expected" "$path" | sha256sum --status -c -
}

btun_stack_download() {
    local arch=$1 stage=$2 root name expected written suffix
    [[ $arch == amd64 || $arch == arm64 ]] || return 1
    root="https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1"
    local root_fallback="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/btun-stack/bin/$arch"
    for name in core bhttp xhttp; do
        expected=$(btun_stack_digest "$arch" "$name") || return 1
        for suffix in '' .sha256; do
            { curl -q -fSsL --proto '=https' --proto-redir '=https' --connect-timeout 10 \
                --max-time 100 --retry 1 --max-filesize 12000000 \
                -o "$stage/$name$suffix" "$root/btun-stack-$arch-$name$suffix" ||
              curl -q -fSsL --proto '=https' --proto-redir '=https' --connect-timeout 10 \
                --max-time 100 --retry 1 --max-filesize 12000000 \
                -o "$stage/$name$suffix" "$root_fallback/$name$suffix"; } ||
                { btun_stack_error "Falha ao baixar $name$suffix. Nada foi alterado."; return 1; }
        done
        [[ $(wc -c < "$stage/$name.sha256") == $((${#name} + 67)) ]] ||
            { btun_stack_error "O manifesto SHA256 de $name não confere."; return 1; }
        written=$(cat "$stage/$name.sha256") || return 1
        [[ $written == "$expected  $name" ]] &&
            btun_stack_verify_binary "$arch" "$name" "$stage/$name" ||
            { btun_stack_error "O SHA256 de $name não confere. Nada foi alterado."; return 1; }
        chmod 0755 "$stage/$name" || return 1
    done
    btun_stack_render_routing > "$stage/routing" &&
        chmod 0755 "$stage/routing" &&
        printf '%s\n' "$bs_sig" > "$stage/.managed"
}

btun_stack_render_unit() {
    local type=$1 port=$2 dest=${3:-22} cert=${4:-} key=${5:-} scope=${6:-local}
    local bind=127.0.0.1 target flags binary deps= credentials= privileges= state=
    [[ $(btun_stack_type "$type") == "$type" ]] || return 1
    btun_stack_port "$port" || return 1
    [[ $scope == local || ( $type == dt-bhttp && $scope == external ) ]] || return 1
    case "$type" in
      core)
        [[ $port == 17300 ]] || return 1
        binary=core
        flags='--tcp-listen=127.0.0.1:17300 --udp-listen= --tun=vpsbtun21 --subnet=10.89.77.0/24 --auth=pam --pam-service=vps-manager-btun21 --stats-file='
        privileges=$'DevicePolicy=closed\nDeviceAllow=/dev/net/tun rw'
        deps='Before=vps-btun-routing.service'
        state='' ;;
      ssh-bhttp|ssh-xhttp)
        btun_stack_port "$dest" && [[ $dest != "$port" ]] || return 1
        target="127.0.0.1:$dest"; bind=0.0.0.0 ;;
      dt-bhttp|dt-xhttp)
        [[ $port != 17300 ]] || return 1
        target=127.0.0.1:17300
        deps=$'Requires=vps-btun-routing.service\nBindsTo=vps-btun-routing.service\nAfter=vps-btun-routing.service'
        [[ $type != dt-xhttp && $scope != external ]] || bind=0.0.0.0 ;;
    esac
    case "$type" in
      *-bhttp)
        binary=bhttp
        flags="--listen=$bind:$port --target=$target" ;;
      *-xhttp)
        [[ $cert =~ ^/[A-Za-z0-9_./-]+$ && $key =~ ^/[A-Za-z0-9_./-]+$ ]] || return 1
        binary=xhttp
        flags="--listen=$bind:$port --target=$target --tls-cert=%d/cert.pem --tls-key=%d/key.pem"
        printf -v credentials 'LoadCredential=cert.pem:%s\nLoadCredential=key.pem:%s' "$cert" "$key" ;;
    esac
    if [[ $type != core ]]; then
        privileges=$'DynamicUser=yes\nPrivateDevices=yes'
        if (( port < 1024 )); then
            privileges+=$'\nAmbientCapabilities=CAP_NET_BIND_SERVICE\nCapabilityBoundingSet=CAP_NET_BIND_SERVICE'
        else privileges+=$'\nCapabilityBoundingSet='
        fi
    fi
    cat <<UNIT
$bs_sig
# listen-port=$port
[Unit]
Description=BTUN COMPLETO 1.0.44 ($type)
After=network.target
$deps
$state

[Service]
Type=exec
ExecStart=$bs_dir/$binary $flags
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
$privileges
$credentials
UNIT
}

btun_stack_render_routing_unit() {
    cat <<UNIT
$bs_sig
[Unit]
Description=Roteamento isolado BTUN COMPLETO
Requires=vps-btun-core.service
BindsTo=vps-btun-core.service
After=vps-btun-core.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$bs_dir/routing start
ExecStop=$bs_dir/routing stop
NoNewPrivileges=yes
ProtectHome=yes
UNIT
}

btun_stack_render_pam() {
    cat <<PAM
$bs_sig
auth requisite pam_succeed_if.so uid >= 1000 quiet
@include common-auth
account requisite pam_succeed_if.so uid >= 1000 quiet
@include common-account
PAM
}

btun_stack_prepare() (
    local bs_dir bs_units bs_pam bs_prefix bs_sig arch work name fd
    local previous=0 committed=0
    btun_stack_paths
    (( EUID == 0 )) || { btun_stack_error 'Execute o menu como root.'; return 1; }
    [[ $(uname -s) == Linux ]] || { btun_stack_error 'Este pacote requer Linux.'; return 1; }
    arch=$(btun_stack_arch "$(uname -m)") || return 1
    for name in curl sha256sum systemctl flock; do
        command -v "$name" >/dev/null || { btun_stack_error "Comando necessário: $name."; return 1; }
    done
    exec {fd}>/run/lock/vps-manager-btun21.lock || return 1
    flock -n "$fd" || { btun_stack_error 'Outro ajuste BTUN está em andamento.'; return 1; }
    if btun_stack_owned_dir; then
        if [[ -x $bs_dir/core && -x $bs_dir/bhttp && -x $bs_dir/xhttp && -x $bs_dir/routing ]] &&
           cmp -s "$bs_dir/routing" <(btun_stack_render_routing) &&
           btun_stack_verify_binary "$arch" core "$bs_dir/core" &&
           btun_stack_verify_binary "$arch" bhttp "$bs_dir/bhttp" &&
           btun_stack_verify_binary "$arch" xhttp "$bs_dir/xhttp"; then
            echo 'BTUN COMPLETO JÁ ESTÁ ATUALIZADO.'
            return 0
        fi
        for name in ssh-bhttp ssh-xhttp dt-bhttp dt-xhttp routing core; do
            case "$(systemctl show -p ActiveState --value "$bs_prefix-$name.service")" in
              inactive|failed) ;;
              *) btun_stack_error 'Pare os serviços da opção 21 antes de atualizar. Nada foi alterado.'; return 1;;
            esac
        done
        [[ -z $(find "$bs_dir" -mindepth 1 -maxdepth 1 ! -name core ! -name bhttp ! -name xhttp \
          ! -name routing ! -name .managed ! -name core.sha256 ! -name bhttp.sha256 ! -name xhttp.sha256 -print) ]] ||
            { btun_stack_error 'A instalação contém arquivos adicionais. Nada foi sobrescrito.'; return 1; }
        previous=1
    elif [[ -e $bs_dir || -L $bs_dir ]]; then
        btun_stack_error "Diretório já existe e não pertence ao instalador: $bs_dir."; return 1
    fi
    umask 077
    work=$(mktemp -d "${bs_dir%/*}/.btun-download.XXXXXX") || return 1
    trap '
      if [[ -d $work/old ]] && (( ! committed )); then
        if ! mv -nT -- "$work/old" "$bs_dir" || [[ -d $work/old ]]; then
          btun_stack_error "Não foi possível restaurar os arquivos. Cópia preservada em $work/old."
          exit 1
        fi
      fi
      rm -rf -- "$work"
    ' EXIT
    install -d -m0755 -- "$work/new" || return 1
    printf 'BAIXANDO E CONFERINDO BTUN 1.0.44 (%s)...\n' "$arch"
    btun_stack_download "$arch" "$work/new" || return 1
    chmod 0644 "$work"/new/*.sha256 "$work/new/.managed" || return 1
    if (( previous )); then mv -T -- "$bs_dir" "$work/old" || return 1; fi
    mv -nT -- "$work/new" "$bs_dir" || return 1
    [[ ! -d $work/new ]] || { btun_stack_error 'Destino criado por outra sessão.'; return 1; }
    committed=1
    echo 'BINÁRIOS INSTALADOS. NENHUM SERVIÇO FOI ATIVADO.'
)

btun_stack_configure() (
    local type=$1 port=$2 ssh_port=${3:-22} cert=${4:-} key=${5:-} scope=${6:-local}
    local bs_dir bs_units bs_pam bs_prefix bs_sig unit old core route work bit
    btun_stack_paths
    (( EUID == 0 )) || return 1
    btun_stack_owned_dir || { btun_stack_error 'Instale os binários na opção 1 primeiro.'; return 1; }
    [[ $(btun_stack_type "$type") == "$type" ]] || return 1
    [[ $scope == local || ( $type == dt-bhttp && $scope == external ) ]] || return 1
    exec {bit}>/run/lock/vps-manager-btun21.lock || return 1
    flock -n "$bit" || { btun_stack_error 'Outro ajuste BTUN está em andamento.'; return 1; }
    unit=$(btun_stack_unit_path "$type")
    core=$(btun_stack_unit_path core)
    route=$(btun_stack_unit_path routing)
    if [[ -e $unit || -L $unit ]]; then
        btun_stack_owned_unit "$type" || { btun_stack_error 'Unidade já existe e não pertence a este menu.'; return 1; }
        if systemctl is-active --quiet "$bs_prefix-$type.service"; then
            btun_stack_error 'Pare o serviço antes de alterar as portas.'; return 1
        fi
        [[ ! -e $unit.d && ! -L $unit.d ]] || { btun_stack_error 'A unidade tem configurações externas.'; return 1; }
    elif [[ "$(systemctl show -p LoadState --value "$bs_prefix-$type.service")" != not-found ]]; then
        btun_stack_error 'Nome da unidade está em uso.'; return 1
    fi
    btun_stack_check_port "$port" "$unit" || return 1
    if [[ $type == *-xhttp ]]; then btun_stack_check_tls "$cert" "$key" || return 1; fi
    if [[ $type == ssh-* ]]; then
        btun_stack_port "$ssh_port" && [[ $port != "$ssh_port" ]] || return 1
        if ! timeout 4 bash -c 'exec 3<>"/dev/tcp/127.0.0.1/$1" && IFS= read -r b <&3 && [[ $b == SSH-* ]]' _ "$ssh_port" 2>/dev/null; then
            btun_stack_error "Sem resposta SSH em 127.0.0.1:$ssh_port."; return 1
        fi
    fi
    umask 077
    work=$(mktemp -d "$bs_units/.vps-btun.XXXXXX") || return 1
    local committed=0 f
    local -a additions=()
    trap '
        if (( ! committed )); then
            for f in "${additions[@]}"; do rm -f -- "$f"; done
            if [[ -f $work/old ]]; then mv -fT -- "$work/old" "$unit"; fi
            systemctl daemon-reload >/dev/null 2>&1 || :
        fi
        rm -rf -- "$work"
    ' EXIT
    if [[ $type == core || $type == dt-* ]]; then
        [[ -f /etc/pam.d/common-auth && -f /etc/pam.d/common-account ]] ||
            { btun_stack_error 'A configuração PAM requer Debian/Ubuntu.'; return 1; }
        if [[ -e $bs_pam || -L $bs_pam ]]; then
            [[ -f $bs_pam && ! -L $bs_pam ]] && cmp -s "$bs_pam" <(btun_stack_render_pam) ||
                { btun_stack_error 'Configuração PAM de mesmo nome não pertence a este menu.'; return 1; }
        else
            btun_stack_render_pam > "$work/pam" && chmod 0644 "$work/pam" &&
                ln -- "$work/pam" "$bs_pam" || return 1
            additions+=("$bs_pam")
        fi
        if ! btun_stack_owned_unit routing; then
            [[ ! -e $route && ! -L $route && ! -e $route.d && ! -L $route.d &&
               "$(systemctl show -p LoadState --value "$bs_prefix-routing.service")" == not-found ]] || return 1
            btun_stack_render_routing_unit > "$work/route" && chmod 0644 "$work/route" &&
                ln -- "$work/route" "$route" || return 1
            additions+=("$route")
        fi
        if [[ $type != core ]] && ! btun_stack_owned_unit core; then
            [[ ! -e $core && ! -L $core && ! -e $core.d && ! -L $core.d &&
               "$(systemctl show -p LoadState --value "$bs_prefix-core.service")" == not-found ]] || return 1
            btun_stack_check_port 17300 || return 1
            btun_stack_render_unit core 17300 > "$work/core" && chmod 0644 "$work/core" &&
                ln -- "$work/core" "$core" || return 1
            additions+=("$core")
        fi
    fi
    btun_stack_render_unit "$type" "$port" "$ssh_port" "$cert" "$key" "$scope" > "$work/unit" &&
        chmod 0644 "$work/unit" || return 1
    if [[ -f $unit ]]; then
        cp -p -- "$unit" "$work/old" && mv -fT -- "$work/unit" "$unit" || return 1
    else
        ln -- "$work/unit" "$unit" || return 1
        additions+=("$unit")
    fi
    systemctl daemon-reload || return 1
    committed=1
    printf 'CONFIGURADO: %s, porta %s. SERVIÇO PARADO.\n' "$type" "$port"
    if [[ $type == dt-bhttp && $scope == external ]]; then
        echo 'No LumeX: LXTUNNEL · BHTTP, IP ou domínio da VPS e a porta acima.'
        echo 'O firewall do sistema e do provedor não foi alterado.'
    fi
)

btun_stack_manage() (
    local action=$1 type=$2
    local bs_dir bs_units bs_pam bs_prefix bs_sig name answer port file bound
    btun_stack_paths
    [[ $(btun_stack_type "$type") == "$type" ]] && btun_stack_owned_unit "$type" ||
        { btun_stack_error 'Perfil não configurado neste menu.'; return 1; }
    name="$bs_prefix-$type.service"
    case "$action" in
      start)
        if systemctl is-active --quiet "$name"; then
            if [[ $type != core ]] || systemctl is-active --quiet "$bs_prefix-routing.service"; then
                echo 'JÁ EM EXECUÇÃO.'; return 0
            fi
        fi
        file=$(btun_stack_unit_path "$type")
        port=$(sed -nE 's/^# listen-port=([0-9]+)$/\1/p' "$file")
        btun_stack_port "$port" || return 1
        bound=
        if [[ $type == dt-bhttp ]]; then
            if grep -Fxq -- "ExecStart=$bs_dir/bhttp --listen=0.0.0.0:$port --target=127.0.0.1:17300" "$file"; then
                bound=external
                echo 'LXPROTO BHTTP externo: qualquer IP de origem pode tentar conectar. O acesso ainda exige conta PAM.'
                echo 'Este transporte não adiciona TLS. Não exponha em redes não confiáveis sem proteção adicional.'
            elif ! grep -Fxq -- "ExecStart=$bs_dir/bhttp --listen=127.0.0.1:$port --target=127.0.0.1:17300" "$file"; then
                btun_stack_error 'Configuração LXPROTO BHTTP não reconhecida; reconfigure pela opção 2.'; return 1
            fi
        fi
        if [[ $type == ssh-* || $type == dt-xhttp || $bound == external ]]; then
            IFS= read -r -p "INICIAR O LISTENER TCP PÚBLICO NA PORTA $port? [s/N]: " answer || return 0
            [[ $answer == [sS] ]] || { echo 'INÍCIO CANCELADO.'; return 0; }
        fi
        if [[ $type == core || $type == dt-* ]]; then
            for c in nft ip python3; do command -v "$c" >/dev/null || { btun_stack_error "Comando necessário: $c."; return 1; }; done
            [[ -c /dev/net/tun ]] || { btun_stack_error 'A VPS não oferece /dev/net/tun.'; return 1; }
            [[ $(cat /proc/sys/net/ipv4/ip_forward) == 1 ]] ||
                { btun_stack_error 'A VPS não tem roteamento IPv4 ativo; nenhum sysctl foi alterado.'; return 1; }
            btun_stack_owned_unit core && btun_stack_owned_unit routing || return 1
            if ! systemctl is-active --quiet "$bs_prefix-core.service"; then
                if ip link show vpsbtun21 >/dev/null 2>&1; then
                    btun_stack_error 'A interface vpsbtun21 já existe.'; return 1
                fi
                btun_stack_check_port 17300 "$(btun_stack_unit_path core)" || return 1
            fi
        fi
        if [[ $type != core ]]; then
            btun_stack_check_port "$port" "$file" || return 1
            systemctl start "$name"
        else
            systemctl start "$bs_prefix-routing.service"
        fi ;;
      stop)
        if [[ $type == core ]]; then
            if systemctl is-active --quiet "$bs_prefix-dt-bhttp.service" ||
               systemctl is-active --quiet "$bs_prefix-dt-xhttp.service"; then
                btun_stack_error 'Pare as conexões LXPROTO BHTTP/XHTTP antes de desligar o núcleo.'; return 1
            fi
            if btun_stack_owned_unit routing; then systemctl stop "$bs_prefix-routing.service" || return 1; fi
        fi
        systemctl stop "$name" ;;
      status) systemctl status --full --no-pager "$name" ;;
      logs)
        if [[ $type == core || $type == dt-* ]]; then
            journalctl -u "$name" -u "$bs_prefix-core.service" -u "$bs_prefix-routing.service" -n 35 --no-pager
        else journalctl -u "$name" -n 35 --no-pager
        fi ;;
      *) return 2 ;;
    esac
)

btun_stack_remove() (
    local bs_dir bs_units bs_pam bs_prefix bs_sig item f answer
    btun_stack_paths
    (( EUID == 0 )) && btun_stack_owned_dir || return 1
    IFS= read -r -p 'DESINSTALAR O BTUN COMPLETO (OPÇÃO 21)? [s/N]: ' answer || return 0
    [[ $answer == [sS] ]] || { echo 'DESINSTALAÇÃO CANCELADA.'; return 0; }
    for item in ssh-bhttp ssh-xhttp dt-bhttp dt-xhttp routing core; do
        if btun_stack_owned_unit "$item"; then
            systemctl stop "$bs_prefix-$item.service" || return 1
            f=$(btun_stack_unit_path "$item")
            rm -- "$f" || return 1
        fi
    done
    if [[ -f $bs_pam && ! -L $bs_pam ]] && cmp -s "$bs_pam" <(btun_stack_render_pam); then rm -- "$bs_pam" || return 1; fi
    rm -f -- "$bs_dir"/{core,bhttp,xhttp,core.sha256,bhttp.sha256,xhttp.sha256,routing,.managed} || return 1
    rmdir -- "$bs_dir" 2>/dev/null || :
    systemctl daemon-reload || return 1
    echo 'BTUN COMPLETO REMOVIDO. A OPÇÃO 18 NÃO FOI ALTERADA.'
)
