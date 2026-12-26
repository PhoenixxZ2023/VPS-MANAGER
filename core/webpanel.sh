#!/usr/bin/env bash
# The current web panel is fetched by pinned commit and checked before activation.
vps_wp_fetch() {
    local dest=$1
    curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 45 \
        -o "$dest" https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/e923752fca0a96a5327bdc8b74804871b2c4c81a/update/panel.py &&
    printf '%s  %s\n' 'f87efada5c6fcaf873f3811732dc6b2db7a58d56a23837a8c4c7125a033edb61' "$dest" |
        sha256sum --status -c - &&
    python3 -c 'import ast, pathlib, sys; ast.parse(pathlib.Path(sys.argv[1]).read_bytes())' "$dest"
}

vps_wp_unit() {
    cat <<'UNIT'
# vps-manager: painel local
[Unit]
Description=VPS-MANAGER Painel Web Local
After=network.target

[Service]
Type=simple
WorkingDirectory=/etc/vps-manager/webpanel
EnvironmentFile=/etc/vps-manager/webpanel/panel-local.env
ExecStart=/usr/bin/env PANEL_HOST=127.0.0.1 PANEL_USER= PANEL_PASS= /usr/bin/python3 /etc/vps-manager/webpanel/app.py
PrivateTmp=true
NoNewPrivileges=true
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
UNIT
}

vps_wp_local() {
    local dropins
    dropins=$(systemctl show -p DropInPaths --value vps-webpanel.service 2>/dev/null) || return 1
    [[ -z $dropins ]] && grep -Fxq '# vps-manager: painel local' /etc/systemd/system/vps-webpanel.service &&
        grep -Fqx 'ExecStart=/usr/bin/env PANEL_HOST=127.0.0.1 PANEL_USER= PANEL_PASS= /usr/bin/python3 /etc/vps-manager/webpanel/app.py' /etc/systemd/system/vps-webpanel.service
}

vps_wp_hash_valid() {
    python3 -c '
import base64, json, sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
    assert isinstance(d["user"],str) and d["user"].strip()
    k,n,s,h=d["hash"].split("$")
    assert k=="pbkdf2_sha256" and 200_000 <= int(n) <= 2_000_000
    assert len(base64.b64decode(s,validate=True))>=16 and len(base64.b64decode(h,validate=True))==32
except (AssertionError, ValueError, TypeError, KeyError, OSError, AttributeError):
    raise SystemExit(1)
' "$1"
}

vps_wp_new_auth() {
    local dest=$1 user=${2:-} pass confirm
    if [[ -z $user ]]; then
        while true; do
            IFS= read -r -p 'Usuário administrador: ' user || return 1
            [[ $user =~ ^[A-Za-z0-9_.-]{1,64}$ ]] && break
            echo 'Usuário inválido: use 1 a 64 letras, números, ponto, hífen ou sublinhado, sem espaços.'
        done
    fi
    [[ $user =~ ^[A-Za-z0-9_.-]{1,64}$ ]] || return 1
    while true; do
        IFS= read -rs -p 'Nova senha (6 a 256 caracteres, sem espaços; digitação oculta): ' pass || return 1
        echo
        if (( ${#pass} < 6 || ${#pass} > 256 )); then
            echo 'A senha precisa ter entre 6 e 256 caracteres. Tente novamente.'
            continue
        fi
        if ! printf '%s' "$pass" | python3 -c '
import sys
text = sys.stdin.read()
sys.exit(any(c.isspace() or ord(c) < 32 or ord(c) == 127 for c in text))
'; then
            echo 'A senha não pode conter espaços nem caracteres de controle. Tente novamente.'
            continue
        fi
        while true; do
            IFS= read -rs -p 'Repita a senha (Enter sozinho para escolher outra): ' confirm || return 1
            echo
            [[ -n $confirm ]] || break
            [[ $pass == "$confirm" ]] && break 2
            echo 'As senhas não coincidem. Repita a confirmação ou pressione Enter para trocar a senha.'
        done
    done
    printf '%s\n%s' "$user" "$pass" | python3 -c '
import base64, hashlib, json, secrets, sys
u, p=sys.stdin.read().split("\n",1)
salt=secrets.token_bytes(16)
iters=600_000
key=hashlib.pbkdf2_hmac("sha256",p.encode(),salt,iters)
enc=lambda b: base64.b64encode(b).decode()
with open(sys.argv[1],"x",encoding="utf-8") as f:
    json.dump({"user":u,"hash":f"pbkdf2_sha256${iters}${enc(salt)}${enc(key)}"},f)
' "$dest"
}

vps_wp_change_password() (
    local base=/etc/vps-manager dir auth stage user answer fd
    (( EUID == 0 )) || { echo 'Execute como root.'; return 1; }
    umask 077
    dir="$base/webpanel"
    auth="$base/panel_auth.json"
    if ! vps_wp_local || [[ ! -d $dir || -L $base || -L $dir || -L $auth || -L $dir/.migration.lock ]]; then
        echo 'Nenhum painel web local gerenciado encontrado. Nada foi alterado.'
        return 1
    fi
    exec {fd}>"$dir/.migration.lock" || return 1
    flock -n "$fd" || { echo 'Já há outra atualização do painel em curso.'; return 1; }
    [[ -f $auth ]] && vps_wp_hash_valid "$auth" || {
        echo 'O painel não tem credenciais válidas para redefinir. Nada foi alterado.'
        return 1
    }
    user=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["user"])' "$auth") || return 1
    [[ $user =~ ^[A-Za-z0-9_.-]{1,64}$ ]] || { echo 'Usuário do painel inválido. Nada foi alterado.'; return 1; }
    printf 'Redefinir a senha de %s apenas no Painel Web SSH?\n' "$user"
    IFS= read -r -p 'Confirmar [s/N]? ' answer || return 1
    [[ $answer == [sS] ]] || { echo 'Cancelado. Nada foi alterado.'; return 0; }
    stage=$(mktemp -d "$dir/.password.XXXXXXXX") || return 1
    trap 'rm -rf -- "$stage"' EXIT
    trap 'exit 1' HUP INT TERM
    vps_wp_new_auth "$stage/auth.json" "$user" &&
        vps_wp_hash_valid "$stage/auth.json" &&
        vps_wp_replace "$stage/auth.json" "$auth" 0600 || {
            echo 'Não foi possível alterar a senha. Confira a mensagem acima.'
            return 1
        }
    echo 'Senha do Painel Web SSH alterada. Use a nova senha no próximo login.'
)

vps_wp_http_probe() {
    curl --disable --noproxy '*' --max-time 2 -fsS "http://127.0.0.1:$1/login" >/dev/null 2>&1
}

vps_wp_healthy() {
    local port=$1 n
    for n in {1..10}; do
        if systemctl is-active --quiet vps-webpanel.service &&
           vps_wp_http_probe "$port"; then
            return 0
        fi
        sleep 1
    done
    return 1
}

vps_wp_deps() {
    /usr/bin/python3 -c 'import flask' >/dev/null 2>&1 ||
        { apt-get install -y python3-flask && /usr/bin/python3 -c 'import flask'; }
}

vps_wp_replace() {
    local src=$1 dest=$2 mode=$3 tmp
    tmp=$(mktemp "${dest%/*}/.panel.XXXXXXXX") || return 1
    if ! install -m "$mode" "$src" "$tmp" || ! mv -fT "$tmp" "$dest"; then
        rm -f -- "$tmp"
        return 1
    fi
}

vps_wp_valid_port() {
    [[ $1 =~ ^[1-9][0-9]{3,4}$ && $1 -ge 1024 && $1 -le 65535 ]]
}

vps_wp_apply() (
    local mode=$1 port=${2:-} stage unit=/etc/systemd/system/vps-webpanel.service
    local base=/etc/vps-manager dir=/etc/vps-manager/webpanel answer generation legacy=0 was_active=0
    local committed=1 i fd dropins default_port candidate
    (( EUID == 0 )) || { echo 'Execute como root.'; return 1; }
    umask 077
    [[ ! -L $base && ! -L $dir && ! -L $unit && ! -L $base/panel_auth.json ]] || {
        echo 'Caminho inesperado (link simbólico); nenhuma configuração alterada.'; return 1;
    }
    install -d -m 0700 "$dir" || return 1
    [[ ! -L $dir/.migration.lock ]] || return 1
    exec {fd}>"$dir/.migration.lock" || return 1
    flock -n "$fd" || { echo 'Já há outra atualização do painel em curso.'; return 1; }
    dropins=$(systemctl show -p DropInPaths --value vps-webpanel.service 2>/dev/null) || dropins=
    [[ -z $dropins ]] || { echo 'A unidade tem ajustes externos. Revise-os antes de migrar.'; return 1; }
    [[ -f $unit ]] && ! vps_wp_local && legacy=1
    systemctl is-active --quiet vps-webpanel.service && was_active=1
    if (( legacy )); then
        echo 'Painel legado: esta migração encerra o acesso público direto. Use um túnel SSH para acessar depois.'
    fi
    if [[ $mode == port && ! -f $unit ]]; then echo 'Instale o painel primeiro.'; return 1; fi
    if [[ -z $port ]]; then
        default_port=$(sed -nE 's/^PANEL_PORT=([0-9]{4,5})$/\1/p' "$dir/panel-local.env" 2>/dev/null) || default_port=
        vps_wp_valid_port "$default_port" || default_port=8181
        while true; do
            IFS= read -r -p "Porta local [${default_port}] (Enter mantém): " candidate || return 1
            port=${candidate:-$default_port}
            vps_wp_valid_port "$port" && break
            echo 'Porta inválida: digite um número de 1024 a 65535.'
        done
    fi
    vps_wp_valid_port "$port" ||
        { echo 'Porta inválida: digite um número de 1024 a 65535.'; return 1; }
    printf 'Ativar painel apenas em 127.0.0.1:%s?\n' "$port"
    IFS= read -r -p 'Confirmar [s/N]? ' answer || return 1
    [[ $answer == [sS] ]] || { echo 'Cancelado.'; return 0; }

    stage=$(mktemp -d "$dir/.stage.XXXXXXXX") || return 1
    local files=("$dir/app.py" "$dir/panel-local.env" "$base/panel_auth.json" "$unit")
    local inputs=("$stage/app.py" "$stage/panel.env" "$stage/auth.json" "$stage/vps-webpanel.service")
    vps_wp_cleanup() {
        if (( ! committed )); then
            systemctl stop vps-webpanel.service || :
            for i in "${!files[@]}"; do
                if [[ -f $stage/backup-$i ]]; then
                    vps_wp_replace "$stage/backup-$i" "${files[i]}" "$([[ $i == 3 ]] && echo 0644 || echo 0600)" ||
                        echo "Falha ao restaurar ${files[i]}." >&2
                else
                    rm -f -- "${files[i]}"
                fi
            done
            systemctl daemon-reload || :
            if (( was_active && ! legacy )); then systemctl start vps-webpanel.service || :; fi
            if (( legacy )); then echo 'O painel legado não foi reaberto após a falha. Corrija a causa e repita a migração.'; fi
        fi
        rm -rf -- "$stage"
    }
    trap vps_wp_cleanup EXIT
    trap 'exit 1' HUP INT TERM

    # Validate the entire staged update before stopping a running service.
    vps_wp_fetch "$stage/app.py" || { echo 'Falha no download ou na integridade. Painel anterior mantido.'; return 1; }
    vps_wp_deps || return 1
    if [[ -f $base/panel_auth.json ]] && vps_wp_hash_valid "$base/panel_auth.json"; then
        echo 'Mantendo o usuário e a senha atuais do painel.'
        cp -- "$base/panel_auth.json" "$stage/auth.json" || return 1
    else
        vps_wp_new_auth "$stage/auth.json" || return 1
    fi
    generation=$(python3 -c 'import secrets; print(secrets.token_hex(32))') || return 1
    printf 'PANEL_SECRET=%s\nPANEL_PORT=%s\n' "$generation" "$port" >"$stage/panel.env" || return 1
    vps_wp_unit >"$stage/vps-webpanel.service" || return 1
    systemd-analyze verify "$stage/vps-webpanel.service" || return 1
    for i in "${!files[@]}"; do
        [[ ! -L ${files[i]} ]] || return 1
        if [[ -e ${files[i]} ]]; then
            [[ -f ${files[i]} ]] && cp -- "${files[i]}" "$stage/backup-$i" || return 1
        fi
    done
    if (( was_active )); then systemctl stop vps-webpanel.service || return 1; fi
    committed=0
    for i in "${!files[@]}"; do
        vps_wp_replace "${inputs[i]}" "${files[i]}" "$([[ $i == 3 ]] && echo 0644 || echo 0600)" || return 1
    done
    if ! systemctl daemon-reload || ! systemctl start vps-webpanel.service || ! vps_wp_healthy "$port"; then
        echo 'O painel não iniciou na porta local. Restaurando os arquivos anteriores.'; return 1
    fi
    committed=1
    systemctl enable vps-webpanel.service >/dev/null || echo 'Painel ativo, mas não foi possível habilitar no boot.'
    # Legacy environment is no longer used by the unit; don't move/delete another tool's config.
    echo 'PAINEL ATIVADO COM SUCESSO'
    printf 'IP da VPS: %s\n' "$(vps_wp_display_ip)"
    echo "Painel ativo somente em http://127.0.0.1:$port."
    echo "Porta HTTP local: $port"
    echo "No computador: ssh -N -L $port:127.0.0.1:$port USUARIO@IP_DA_VPS"
    echo "Depois, abra http://127.0.0.1:$port no navegador."
)

# TLS separado do LumeX. Nenhuma rota, DNS ou firewall é alterado aqui.
vps_wp_tls_valid_domain() {
    local LC_ALL=C
    [[ ${#1} -le 253 &&
       $1 =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])?$ ]]
}

vps_wp_tls_certificate() {
    local dir=$1 domain=$2
    vps_wp_tls_valid_domain "$domain" || return 1
    (
        umask 077
        openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 365 \
            -subj "/CN=$domain" -addext "subjectAltName=DNS:$domain" \
            -addext 'basicConstraints=critical,CA:FALSE' \
            -addext 'extendedKeyUsage=serverAuth' \
            -keyout "$dir/server.key" -out "$dir/server.crt" 2>"$dir/openssl.log" &&
        openssl verify -CAfile "$dir/server.crt" -purpose sslserver \
            -verify_hostname "$domain" "$dir/server.crt" >/dev/null
    )
}

vps_wp_tls_config() {
    local dir=$1 frontend=$2 backend=$3
    cat <<CONFIG
foreground = yes
pid =
[wp-tls]
client = no
accept = 127.0.0.1:$frontend
connect = 127.0.0.1:$backend
cert = $dir/server.crt
key = /run/credentials/vps-webpanel-tls.service/server.key
sslVersionMin = TLSv1.2
CONFIG
}

vps_wp_tls_unit() {
    local dir=$1 stunnel=$2
    cat <<UNIT
# vps-manager: TLS de origem do painel local
[Unit]
Description=VPS-MANAGER HTTPS local do painel
After=vps-webpanel.service
Requires=vps-webpanel.service
PartOf=vps-webpanel.service

[Service]
Type=simple
DynamicUser=yes
LoadCredential=server.key:$dir/server.key
ExecStart=$stunnel $dir/stunnel.conf
Restart=on-failure
RestartSec=3
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
RestrictAddressFamilies=AF_INET AF_UNIX
IPAddressDeny=any
IPAddressAllow=localhost

[Install]
WantedBy=multi-user.target
UNIT
}

vps_wp_tls_health() {
    local crt=$1 domain=$2 port=$3
    curl --disable --noproxy '*' --proto '=https' --cacert "$crt" \
        --resolve "$domain:$port:127.0.0.1" --max-time 3 -fsS \
        "https://$domain:$port/login" >/dev/null
}

vps_wp_tls_show() {
    local dir=/etc/vps-manager/webpanel-tls domain port
    [[ -r $dir/domain && -r $dir/port ]] || { echo 'HTTPS local não configurado.'; return 1; }
    IFS= read -r domain <"$dir/domain" && IFS= read -r port <"$dir/port" || return 1
    vps_wp_tls_valid_domain "$domain" && vps_wp_valid_port "$port" || return 1
    printf '\nDomínio: %s\nOrigem do Cloudflare Tunnel: https://127.0.0.1:%s\nOrigin Server Name: %s\nCA Pool: %s/server.crt\n' "$domain" "$port" "$domain" "$dir"
    openssl x509 -in "$dir/server.crt" -noout -enddate
    if vps_wp_tls_health "$dir/server.crt" "$domain" "$port"; then
        echo 'HTTPS local ativo, com certificado verificado.'
    else
        echo 'HTTPS local não respondeu ou o certificado não pôde ser verificado.'
    fi
    printf 'IP da VPS: %s\n' "$(vps_wp_display_ip)"
    echo 'No Cloudflare: mantenha a validação TLS ligada e habilite Protect with Access antes de publicar.'
    echo 'A chave privada não sai da VPS. O navegador usa o certificado público do Cloudflare.'
}

vps_wp_tls_install() (
    local dir=/etc/vps-manager/webpanel-tls unit=/etc/systemd/system/vps-webpanel-tls.service
    local backend domain frontend preferred=8444 confirm bin stage='' fd published=0 done_tls=0 n
    (( EUID == 0 )) || { echo 'Execute como root.'; return 1; }
    umask 077
    vps_wp_local || { echo 'Instale primeiro o Painel Web Local na opção 01.'; return 1; }
    backend=$(sed -nE 's/^PANEL_PORT=([0-9]{4,5})$/\1/p' /etc/vps-manager/webpanel/panel-local.env) || return 1
    vps_wp_valid_port "$backend" && vps_wp_healthy "$backend" ||
        { echo 'O painel local precisa estar ativo antes de configurar HTTPS.'; return 1; }
    bin=$(command -v stunnel4 || command -v stunnel) || {
        echo 'Dependência ausente. No Ubuntu/Debian, instale com: apt-get install stunnel4'; return 1;
    }
    [[ $bin =~ ^/[A-Za-z0-9_./-]+$ && -x $bin ]] || return 1
    command -v openssl >/dev/null || return 1
    IFS= read -r -p 'Subdomínio do painel, sem https://: ' domain || return 1
    domain=${domain,,}
    vps_wp_tls_valid_domain "$domain" ||
        { echo 'Subdomínio inválido. Não use URL, porta, barra ou curinga.'; return 1; }
    [[ $backend != 8444 ]] || preferred=8445
    IFS= read -r -p "Porta HTTPS local [$preferred]: " frontend || return 1
    frontend=${frontend:-$preferred}
    vps_wp_valid_port "$frontend" && [[ $frontend != "$backend" ]] ||
        { echo 'Escolha uma porta entre 1024 e 65535 diferente da porta HTTP do painel.'; return 1; }
    printf 'Criar certificado exclusivo de %s e ativar HTTPS apenas em 127.0.0.1:%s?\n' "$domain" "$frontend"
    IFS= read -r -p 'Confirmar [s/N]? ' confirm || return 1
    [[ $confirm == [sS] ]] || return 0
    [[ ! -L /etc/vps-manager && ! -L /etc/vps-manager/.webpanel-tls.lock ]] || return 1
    exec {fd}>/etc/vps-manager/.webpanel-tls.lock || return 1
    flock -n "$fd" || { echo 'Outra configuração de HTTPS está em curso.'; return 1; }
    if [[ -e $dir || -L $dir || -e $unit || -L $unit ]] ||
       [[ $(systemctl show -p LoadState --value vps-webpanel-tls.service 2>/dev/null) != not-found ]]; then
        echo 'Já existe uma configuração de HTTPS local; nenhum certificado foi substituído.'
        return 1
    fi
    stage=$(mktemp -d /etc/vps-manager/.tls.XXXXXXXX) || return 1
    tls_cleanup() {
        if (( published && ! done_tls )); then
            systemctl stop vps-webpanel-tls.service || :
            rm -f -- "$unit"
            rm -rf -- "$dir"
            systemctl daemon-reload || :
        fi
        rm -rf -- "$stage"
    }
    trap tls_cleanup EXIT
    trap 'exit 1' HUP INT TERM
    vps_wp_tls_certificate "$stage" "$domain" ||
        { echo 'Não foi possível gerar ou verificar o certificado.'; return 1; }
    rm -f -- "$stage/openssl.log"
    vps_wp_tls_config "$dir" "$frontend" "$backend" >"$stage/stunnel.conf" || return 1
    vps_wp_tls_unit "$dir" "$bin" >"$stage/vps-webpanel-tls.service" || return 1
    printf '%s\n' "$domain" >"$stage/domain" && printf '%s\n' "$frontend" >"$stage/port" || return 1
    systemd-analyze verify "$stage/vps-webpanel-tls.service" || return 1
    mkdir -m 0755 -- "$dir" || return 1
    published=1
    install -m 0600 "$stage/server.key" "$dir/server.key" || return 1
    install -m 0644 "$stage/server.crt" "$stage/stunnel.conf" "$stage/domain" "$stage/port" "$dir/" || return 1
    vps_wp_replace "$stage/vps-webpanel-tls.service" "$unit" 0644 || return 1
    systemctl daemon-reload && systemctl start vps-webpanel-tls.service ||
        { echo 'Falha ao iniciar HTTPS local; painel HTTP original mantido.'; return 1; }
    for n in {1..8}; do
        if vps_wp_tls_health "$dir/server.crt" "$domain" "$frontend" 2>/dev/null; then
            done_tls=1
            systemctl enable vps-webpanel-tls.service >/dev/null ||
                echo 'HTTPS ativo, mas não foi habilitado para iniciar no boot.'
            vps_wp_tls_show
            return 0
        fi
        sleep 1
    done
    echo 'O teste HTTPS falhou. Verifique se a porta escolhida está livre. Painel HTTP original mantido.'
    return 1
)

vps_wp_display_ip() {
    local addr=''
    IFS=$' \t' read -r addr _ <<<"${IP:-}"
    if [[ $addr =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ || ( $addr == *:* && $addr =~ ^[0-9A-Fa-f:.]+$ ) ]]; then
        printf '%s\n' "$addr"
    else
        printf '%s\n' 'não identificado'
    fi
}

vps_wp_http_port() {
    local port
    port=$(sed -nE 's/^PANEL_PORT=([0-9]{4,5})$/\1/p' /etc/vps-manager/webpanel/panel-local.env 2>/dev/null) || return 1
    vps_wp_valid_port "$port" || return 1
    printf '%s\n' "$port"
}

vps_wp_service_state() {
    local state
    state=$(systemctl show -p LoadState -p ActiveState --value "$1" 2>/dev/null) || :
    case $'\n'"$state"$'\n' in
        *$'\nnot-found\n'*) printf '%s\n' 'NÃO CONFIGURADO' ;;
        *$'\nactive\n'*) printf '%s\n' 'ATIVO' ;;
        *$'\nactivating\n'*) printf '%s\n' 'INICIANDO' ;;
        *$'\nfailed\n'*) printf '%s\n' 'FALHOU' ;;
        *$'\ninactive\n'*) printf '%s\n' 'PARADO' ;;
        *) printf '%s\n' 'NÃO VERIFICADO' ;;
    esac
}

vps_wp_show_status() {
    local hport='' tport='' domain='' hstate tstate hlabel tlabel
    local tls=/etc/vps-manager/webpanel-tls
    hstate=$(vps_wp_service_state vps-webpanel.service)
    tstate=$(vps_wp_service_state vps-webpanel-tls.service)
    hport=$(vps_wp_http_port) || hport=''
    if [[ $hstate == ATIVO ]]; then
        if ! vps_wp_local; then
            hstate='LEGADO / NÃO VERIFICADO'
            hport=''
        elif [[ -z $hport ]] || ! vps_wp_http_probe "$hport"; then
            hstate='SEM RESPOSTA'
        fi
    fi
    [[ ! -r $tls/domain ]] || IFS= read -r domain <"$tls/domain"
    [[ ! -r $tls/port ]] || IFS= read -r tport <"$tls/port"
    vps_wp_valid_port "$tport" || tport=''
    vps_wp_tls_valid_domain "$domain" || domain=''
    if [[ $tstate == ATIVO ]] &&
       { [[ -z $domain || -z $tport ]] || ! vps_wp_tls_health "$tls/server.crt" "$domain" "$tport" 2>/dev/null; }; then
        tstate='NÃO VALIDADO'
    fi
    hlabel="PAINEL HTTP: $hstate${hport:+ | 127.0.0.1:$hport}"
    tlabel="HTTPS LOCAL: $tstate${tport:+ | 127.0.0.1:$tport}"
    local rows=("IP DA VPS: $(vps_wp_display_ip)" "$hlabel" "$tlabel")
    [[ -z $domain ]] || rows+=("DOMÍNIO CONFIGURADO: $domain")
    if declare -F vmt_submenu_info >/dev/null; then
        vmt_submenu_info "${rows[0]}"
        if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then
            # Não passe sequências ANSI dentro do texto quebrado em várias linhas.
            vmt_submenu_row "${rows[1]}" '' "$([[ $hstate == ATIVO ]] && printf %s "$VMT_OK" || printf %s "$VMT_D")"
            vmt_submenu_row "${rows[2]}" '' "$([[ $tstate == ATIVO ]] && printf %s "$VMT_OK" || printf %s "$VMT_D")"
        else
            vmt_submenu_info "${rows[1]}"
            vmt_submenu_info "${rows[2]}"
        fi
        [[ -z $domain ]] || vmt_submenu_info "${rows[3]}"
    else
        printf '%s\n' "${rows[@]}"
    fi
}

vps_wp_menu_view() {
    local VMT_SCREEN=webpanel VMT_SUBMENU=1
    local options=(
        1 'INSTALAR PAINEL' 2 'ALTERAR PORTA LOCAL' 3 'PARAR PAINEL'
        4 'REINICIAR PAINEL LOCAL' 5 'ATUALIZAR / MIGRAR PARA ACESSO LOCAL'
        6 'CONFIGURAR DOMÍNIO HTTPS (LOCAL)' 7 'VER DOMÍNIO E CERTIFICADO'
        8 'HTTPS COM NGINX (IP OU DOMÍNIO)' 9 'ALTERAR SENHA DO PAINEL'
        0 'VOLTAR'
    )
    if declare -F vmt_submenu_open >/dev/null; then
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'PAINEL WEB SSH'
        vps_wp_show_status
        vmt_group 'OPÇÕES DO PAINEL' "${options[@]}"
        vmt_prompt webpanel
    else
        local i
        printf '\nVPS-MANAGER / PAINEL WEB SSH\n\n'
        vps_wp_show_status
        printf '\nOPÇÕES DO PAINEL\n'
        for (( i=0; i<${#options[@]}; i+=2 )); do
            printf '[%02d] . %s\n' "${options[i]}" "${options[i+1]}"
        done
        printf 'Escolha: '
    fi
}

menu_webpanel_gestion() {
    local choice port VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    while true; do
        clear 2>/dev/null || :
        vps_wp_menu_view
        IFS= read -r choice || return 0
        if declare -F vmt_after_box_input >/dev/null; then vmt_after_box_input; fi
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
        case "$choice" in
            1|5) vps_wp_apply install || : ;;
            2) IFS= read -r -p 'Nova porta (1024 a 65535): ' port || return 0
               [[ -n $port ]] && vps_wp_apply port "$port" ;;
            3) systemctl stop vps-webpanel.service && echo 'Painel parado.' ;;
            4) if vps_wp_local && port=$(vps_wp_http_port); then
                   if systemctl restart vps-webpanel.service && vps_wp_healthy "$port"; then
                       printf 'PAINEL ATIVO | HTTP local: http://127.0.0.1:%s | IP da VPS: %s\n' "$port" "$(vps_wp_display_ip)"
                   else
                       echo 'Não foi possível confirmar o painel ativo. Consulte os logs do serviço.'
                   fi
               else echo 'Instale ou migre o painel para acesso local primeiro.'; fi ;;
            6) vps_wp_tls_install || : ;;
            7) vps_wp_tls_show || : ;;
            8) vps_wp_nginx_menu || : ;;
            9) vps_wp_change_password || : ;;
            0) return 0 ;;
            *) echo 'Opção inválida.' ;;
        esac
        IFS= read -r -p 'Enter para voltar...' choice || return 0
    done
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then vps_wp_apply install "${1:-}"; fi
