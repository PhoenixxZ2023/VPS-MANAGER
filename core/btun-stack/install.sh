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
        dt-bhttp) echo 17081;;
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

btun_stack_extract() {
    local source=$1 target=$2 digest
    [[ -f $source && -r $source ]] || { btun_stack_error 'ZIP do servidor não encontrado.'; return 1; }
    digest=$(sha256sum < "$source") || return 1
    case "${digest%% *}" in
      346e561855e51244a917a32a9097bca87a08ae05e0c72f8f7ebfb098f9477fe3|b26fbf56401d8c6d1fc8dd0eca5de9e71f06ac63adba6cdda088561f028d38da) ;;
      *) btun_stack_error 'SHA256 diferente dos pacotes BTUN 1.0.44 aceitos.'; return 1;;
    esac
    python3 - "$source" "$target" <<'PY'
import pathlib,re,sys,zipfile
src,base=sys.argv[1],pathlib.Path(sys.argv[2])
rule=re.compile(r'btun-server/(?:go\.mod|(?:cmd/(?:bilola-server|xhttp-server|btun-server)|internal/[a-z]+)/(?:[a-zA-Z0-9_]+\.go))')
with zipfile.ZipFile(src) as z:
    for item in z.infolist():
        if not rule.fullmatch(item.filename):
            continue
        p=base/pathlib.PurePosixPath(item.filename)
        p.parent.mkdir(parents=True,exist_ok=True)
        with p.open('xb') as f:
            f.write(z.read(item))
PY
}

btun_stack_build() (
    set -e
    local source=$1 stage=$2
    local machine
    machine=$(uname -m)
    case "$machine" in
       x86_64|amd64|aarch64|arm64) ;;
       *) btun_stack_error 'Arquitetura não suportada (use AMD64 ou ARM64).'; return 1;;
    esac
    for tool in go cc python3 sha256sum; do
        command -v "$tool" >/dev/null || { btun_stack_error "Comando necessário: $tool."; return 1; }
    done
    [[ -r /usr/include/security/pam_appl.h ]] ||
      { btun_stack_error 'Falta libpam0g-dev. Instale também build-essential e Go 1.21+.'; return 1; }
    btun_stack_extract "$source" "$stage/source" || return 1
    cd -- "$stage/source/btun-server" || return 1
    export GO111MODULE=on GOTOOLCHAIN=local GOPROXY=off GOWORK=off GOENV=off GOFLAGS= GOOS=linux
    export GOCACHE="$stage/cache" GOPATH="$stage/gopath"
    unset GOARCH GOARM GOAMD64
    CGO_ENABLED=1 go build -mod=readonly -buildvcs=false -trimpath -o "$stage/core" ./cmd/btun-server || return 1
    CGO_ENABLED=0 go build -mod=readonly -buildvcs=false -trimpath -o "$stage/bhttp" ./cmd/bilola-server || return 1
    CGO_ENABLED=0 go build -mod=readonly -buildvcs=false -trimpath -o "$stage/xhttp" ./cmd/xhttp-server || return 1
    printf '%s\n' "$bs_sig" > "$stage/.managed" || return 1
    btun_stack_render_routing > "$stage/routing" || return 1
    install -m0755 -d -- "$stage/bin" || return 1
    install -m0755 -- "$stage/core" "$stage/bhttp" "$stage/xhttp" "$stage/routing" "$stage/bin/" || return 1
    install -m0644 -- "$stage/.managed" "$stage/bin/.managed" || return 1
)

btun_stack_render_unit() {
    local type=$1 port=$2 dest=${3:-22} cert=${4:-} key=${5:-}
    local bind=127.0.0.1 target flags binary deps= credentials= privileges= state=
    [[ $(btun_stack_type "$type") == "$type" ]] || return 1
    btun_stack_port "$port" || return 1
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
        [[ $type != dt-xhttp ]] || bind=0.0.0.0 ;;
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
    local bs_dir bs_units bs_pam bs_prefix bs_sig work
    btun_stack_paths
    (( EUID == 0 )) || { btun_stack_error 'Execute o menu como root.'; return 1; }
    if btun_stack_owned_dir && [[ -x $bs_dir/core && -x $bs_dir/bhttp && -x $bs_dir/xhttp && -x $bs_dir/routing ]]; then
        printf '%s\n' 'Os binários BTUN completos já estão instalados.'
        return 0
    fi
    [[ ! -e $bs_dir && ! -L $bs_dir ]] || { btun_stack_error "Diretório já existe: $bs_dir."; return 1; }
    umask 077
    work=$(mktemp -d "${bs_dir%/*}/.btun-build.XXXXXX") || return 1
    trap 'rm -rf -- "$work"' EXIT
    echo 'CONFERINDO O ZIP E COMPILANDO OS TRÊS SERVIDORES...'
    # Copia antes da conferência para não extrair bytes de arquivo que possa mudar.
    cp -- "$1" "$work/source.zip" || return 1
    btun_stack_build "$work/source.zip" "$work" || return 1
    chmod 0755 "$work/bin" || return 1
    mv -nT -- "$work/bin" "$bs_dir" || return 1
    [[ ! -e $work/bin ]] || { btun_stack_error 'Diretório criado por outra sessão; nada foi sobrescrito.'; return 1; }
    echo 'BINÁRIOS INSTALADOS. NENHUM SERVIÇO FOI ATIVADO.'
)

btun_stack_configure() (
    local type=$1 port=$2 ssh_port=${3:-22} cert=${4:-} key=${5:-}
    local bs_dir bs_units bs_pam bs_prefix bs_sig unit old core route work bit
    btun_stack_paths
    (( EUID == 0 )) || return 1
    btun_stack_owned_dir || { btun_stack_error 'Instale os binários na opção 1 primeiro.'; return 1; }
    [[ $(btun_stack_type "$type") == "$type" ]] || return 1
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
    btun_stack_render_unit "$type" "$port" "$ssh_port" "$cert" "$key" > "$work/unit" &&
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
        if [[ $type == ssh-* || $type == dt-xhttp ]]; then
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
                btun_stack_error 'Pare as conexões DTPROTO BHTTP/XHTTP antes de desligar o núcleo.'; return 1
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
    rm -f -- "$bs_dir"/{core,bhttp,xhttp,routing,.managed} || return 1
    rmdir -- "$bs_dir" 2>/dev/null || :
    systemctl daemon-reload || return 1
    echo 'BTUN COMPLETO REMOVIDO. A OPÇÃO 18 NÃO FOI ALTERADA.'
)
