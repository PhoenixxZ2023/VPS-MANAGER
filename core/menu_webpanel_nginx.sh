#!/bin/bash
# HTTPS opt-in para o painel administrativo. Nunca muda o bind do backend.
vps_wp_nginx_ipv4() {
    python3 -c '
import ipaddress, sys
a = ipaddress.IPv4Address(sys.argv[1])
assert not (a.is_unspecified or a.is_loopback or a.is_multicast or a.is_link_local)
' "$1" 2>/dev/null
}

vps_wp_nginx_dns_matches() {
    python3 -c '
import socket, sys
expected = sys.argv[2]
answers = {row[4][0] for row in socket.getaddrinfo(sys.argv[1], 80, type=socket.SOCK_STREAM)}
assert answers == {expected}
' "$1" "$2" 2>/dev/null
}

vps_wp_nginx_config() {
    local mode=$1 host=$2 port=$3 admin=$4 backend=$5 root=$6 cert=$7 key=$8 identity=${9:-} validation=${10:-http80}
    local peer_re=${admin//./[.]}
    echo '# VPS-MANAGER: site dedicado do Painel Web SSH'
    if [[ $mode == domain && $validation == manual81 ]]; then
        [[ $port == 443 ]] || return 1
        cat <<CONF
server {
    listen 81;
    server_name $host;
    if (\$host != "$host") { return 421; }
    if (\$request_method !~ ^(GET|HEAD)\$) { return 405; }
    return 308 https://$host\$request_uri;
}
CONF
    elif [[ $mode == acme || $mode == domain ]]; then
        cat <<CONF
server {
    listen 80;
    server_name $host;
    if (\$host != "$host") { return 421; }
    location ^~ /.well-known/acme-challenge/ {
        root $root;
        default_type text/plain;
        allow all;
        auth_basic off;
        try_files \$uri =404;
    }
    location / { return 404; }
}
CONF
    fi
    [[ $mode != acme ]] || return 0
    if [[ $mode == domain ]]; then
        [[ -n $identity ]] || return 1
        cat <<'CONF'
map "$request_method:$uri" $vps_ssh_panel_login_peer {
    default "";
    "POST:/login" $realip_remote_addr;
}
limit_req_zone $vps_ssh_panel_login_peer zone=vps_ssh_panel_login:1m rate=6r/m;
CONF
    fi
    cat <<CONF
server {
    listen $port ssl;
    server_name $host;
    ssl_certificate $cert;
    ssl_certificate_key $key;
    ssl_protocols TLSv1.2 TLSv1.3;
    if (\$host != "$host") { return 421; }
    location / {
CONF
    if [[ $mode == ip ]]; then
        cat <<CONF
        if (\$realip_remote_addr !~ "^(127[.]0[.]0[.]1|$peer_re)\$") { return 403; }
        allow $admin;
        allow 127.0.0.1;
        deny all;
        proxy_set_header X-VPS-Manager-Proxy-Token "";
        proxy_set_header X-VPS-Manager-Client-IP "";
CONF
    else
        cat <<CONF
        include $identity;
        proxy_set_header X-VPS-Manager-Client-IP \$realip_remote_addr;
        limit_req zone=vps_ssh_panel_login burst=4 nodelay;
        limit_req_status 429;
CONF
    fi
    cat <<CONF
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For \$realip_remote_addr;
        proxy_hide_header X-VPS-Manager-Web;
        add_header X-VPS-Manager-Web "painel-ssh" always;
        # O painel já emite HttpOnly e SameSite=Lax. Acrescenta Secure
        # no vhost HTTPS, também no Nginx 1.18 (sem proxy_cookie_flags).
        proxy_cookie_path "~^/\$" "/; Secure";
        proxy_pass http://127.0.0.1:$backend;
    }
}
CONF
}

vps_wp_nginx_reload() {
    local file=$1 out
    nginx -t || return 1
    out=$(nginx -T 2>&1) || { echo 'Não foi possível conferir a configuração ativa do Nginx.' >&2; return 1; }
    if ! grep -Fxq "# configuration file $file:" <<<"$out" ||
        grep -qi 'conflicting server name' <<<"$out"; then
        echo 'O arquivo não é carregado pelo Nginx ou há domínio duplicado. Alteração cancelada.' >&2
        return 1
    fi
    systemctl reload nginx.service
}

vps_wp_nginx_probes() {
    local mode=$1 host=$2 port=$3 cert=$4 headers
    local opts=()
    [[ $mode != ip ]] || opts=(--cacert "$cert")
    headers=$(curl --disable --noproxy '*' --proto '=https' -fsS --max-time 4 \
        "${opts[@]}" --connect-to "$host:$port:127.0.0.1:$port" -D - -o /dev/null "https://$host:$port/login") || return 1
    grep -Eiq '^X-VPS-Manager-Web: painel-ssh[[:space:]]*$' <<<"$headers"
}

vps_wp_nginx_probe_http81() {
    local host=$1 headers
    headers=$(curl --disable --noproxy '*' --proto '=http' --max-time 4 \
        --connect-to "$host:81:127.0.0.1:81" -D - -o /dev/null "http://$host:81/login") || return 1
    grep -Eq '^HTTP/1\.[01] 308 ' <<<"$headers" &&
        sed 's/\r$//' <<<"$headers" | grep -Fxiq "Location: https://$host/login"
}

vps_wp_nginx_issue_manual() {
    local host=$1 name=$2
    certbot certonly --manual --preferred-challenges dns --cert-name "$name" \
        -d "$host" --agree-tos --keep-until-expiring
}

vps_wp_nginx_ports_safe() {
    local port sockets
    for port in "$@"; do
        sockets=$(ss -H -ltnp "sport = :$port") || return 1
        if [[ -n $sockets ]] && grep -qvF '"nginx"' <<<"$sockets"; then
            printf 'A porta %s já pertence a outro serviço. Nada foi substituído.\n' "$port" >&2
            return 1
        fi
    done
}

# 443 é a exceção HTTPS padrão; portas alternativas devem ser não privilegiadas.
vps_wp_nginx_domain_port_valid() {
    [[ $1 == 443 ]] || vps_wp_valid_port "$1"
}

vps_wp_nginx_domain_port() {
    local backend=$1 host=$2 file="$3/vps-manager-webpanel-domain.conf"
    local default=443 previous='' selected
    if [[ -f $file && ! -L $file ]] && grep -Fxq "# vps-manager-webpanel domain $host" "$file"; then
        previous=$(sed -nE 's/^[[:space:]]*listen ([0-9]{1,5}) ssl;$/\1/p' "$file") || previous=''
        if vps_wp_nginx_domain_port_valid "$previous" && [[ $previous != "$backend" ]]; then
            default=$previous
        fi
    fi
    while true; do
        IFS= read -r -p "Porta HTTPS externa [$default] (Enter mantém): " selected || return 1
        selected=${selected:-$default}
        if vps_wp_nginx_domain_port_valid "$selected" && [[ $selected != "$backend" ]]; then
            printf '%s\n' "$selected"
            return 0
        fi
        echo 'Escolha 443 ou uma porta de 1024 a 65535 diferente da porta do painel HTTP local.' >&2
    done
}

vps_wp_nginx_identity() (
    local work=$1 directory=$2 backend=$3 app=/etc/vps-manager/webpanel/app.py
    local token_file=/etc/vps-manager/webpanel/nginx-proxy.token token fd
    umask 077
    [[ ! -L ${app%/*}/.migration.lock && ! -L $app && -f $app && ! -L $token_file ]] || return 1
    exec {fd}>"${app%/*}/.migration.lock" || return 1
    flock -n "$fd" || { echo 'Outra atualização do painel está em curso.'; return 1; }
    vps_wp_hash_valid /etc/vps-manager/panel_auth.json ||
        { echo 'Configure o login do painel local antes de publicar HTTPS.'; return 1; }
    vps_wp_fetch "$work/bridge.py" || return 1

    if [[ ! -e $token_file ]]; then
        python3 -c 'import secrets; print(secrets.token_hex(32))' >"$work/proxy-token" &&
            vps_wp_replace "$work/proxy-token" "$token_file" 0600 || return 1
    fi
    [[ -f $token_file && $(stat -c '%u:%a' "$token_file") == 0:600 ]] || return 1
    IFS= read -r token <"$token_file" || return 1
    [[ $token =~ ^[0-9a-f]{64}$ ]] || return 1
    printf 'proxy_set_header X-VPS-Manager-Proxy-Token "%s";\n' "$token" >"$work/identity.conf" &&
        vps_wp_replace "$work/identity.conf" "$directory/identity.conf" 0600 || return 1
    if ! cmp -s "$work/bridge.py" "$app"; then
        cp -- "$app" "$work/bridge-before.py" || return 1
        vps_wp_replace "$work/bridge.py" "$app" 0600 || return 1
        if ! systemctl restart vps-webpanel.service || ! vps_wp_healthy "$backend"; then
            vps_wp_replace "$work/bridge-before.py" "$app" 0600 && systemctl restart vps-webpanel.service || :
            echo 'Falha ao validar o painel atualizado; não foi publicado.' >&2
            return 1
        fi
    fi
)

vps_wp_nginx_setup() (
    local mode=$1 validation=${2:-http80} base=/etc/vps-manager/webpanel-nginx conf=/etc/nginx/conf.d
    local file backend addr host admin='' port answer packages=() cert key dir lock stage marker
    local touched=0 ok=0 had_file=0 created_ip_cert=0 attempt cert_name
    [[ $mode == domain || $mode == ip ]] && (( EUID == 0 )) || return 1
    [[ $validation == http80 || ( $validation == manual81 && $mode == domain ) ]] || return 1
    umask 077
    vps_wp_local && backend=$(vps_wp_http_port) && vps_wp_http_probe "$backend" ||
        { echo 'Instale e ative primeiro o Painel Web Local na opção 01.'; return 1; }

    addr=$(vps_wp_display_ip)
    if [[ $mode == ip ]]; then
        IFS= read -r -p "IPv4 público da VPS [$addr]: " answer || return 1
        addr=${answer:-$addr}
        IFS= read -r -p 'Seu IPv4 público (único IP autorizado a acessar): ' admin || return 1
        vps_wp_nginx_ipv4 "$admin" || { echo 'Informe um IPv4 válido, sem faixa ou máscara.'; return 1; }
    fi
    vps_wp_nginx_ipv4 "$addr" || { echo 'IPv4 público da VPS não identificado. Verifique o IP mostrado no menu principal.'; return 1; }

    if [[ $mode == domain ]]; then
        IFS= read -r -p 'Domínio do painel, sem https://: ' host || return 1
        host=${host,,}
        vps_wp_tls_valid_domain "$host" || { echo 'Domínio inválido.'; return 1; }
        if [[ $validation == manual81 ]]; then port=443
        else port=$(vps_wp_nginx_domain_port "$backend" "$host" "$conf") || return 1; fi
        vps_wp_nginx_dns_matches "$host" "$addr" || {
            echo 'O domínio precisa resolver somente para o IPv4 da VPS. Use um A Somente DNS, sem proxy, e confira se não há AAAA incorreto.'
            return 1
        }
        if [[ $validation == manual81 ]]; then
            echo 'HTTP na 81 (só redireciona), HTTPS na 443. Este site não usa a 80.'
            echo 'Sem token: crie o TXT quando o Certbot pedir. A renovação também será manual.'
            echo 'Outros sites e certificados não serão alterados.'
        else
            echo 'A validação Let’s Encrypt exige que a porta 80 externa chegue ao Nginx. O script não abre portas.'
        fi
    else
        host=$addr
        IFS= read -r -p 'Porta externa HTTPS por IP [9443]: ' port || return 1
        port=${port:-9443}
        vps_wp_valid_port "$port" && [[ $port != "$backend" ]] || { echo 'Porta inválida ou já usada pelo backend.'; return 1; }
        echo 'Acesso por IP usa certificado autoassinado. Confie no certificado público no dispositivo; não ignore alertas.'
    fi

    command -v ss >/dev/null || { echo 'Comando ss não encontrado.'; return 1; }
    if [[ $validation == manual81 ]]; then vps_wp_nginx_ports_safe 81 443 || return 1
    elif [[ $mode == domain ]]; then vps_wp_nginx_ports_safe 80 "$port" || return 1
    else vps_wp_nginx_ports_safe "$port" || return 1; fi
    if ! command -v nginx >/dev/null; then
        if [[ $validation == manual81 ]]; then
            echo 'O Nginx precisa estar instalado. O pacote padrão pode abrir a porta 80; configure-o antes de usar esta opção.'
            return 1
        fi
        # O site padrão do pacote Nginx usa HTTP 80, não HTTPS 443.
        vps_wp_nginx_ports_safe 80 || return 1
        packages+=(nginx)
    fi
    if [[ $mode == domain ]] && ! command -v certbot >/dev/null; then packages+=(certbot); fi
    if (("${#packages[@]}")); then
        command -v apt-get >/dev/null || { echo 'Instale Nginx e, para domínio, Certbot pelo gerenciador da distribuição.'; return 1; }
        printf 'Pacotes que serão instalados: %s\n' "${packages[*]}"
    fi

    if [[ $mode == domain ]]; then
        printf 'Publicar HTTPS em %s:%s com login obrigatório, de qualquer rede?\n' "$host" "$port"
        echo 'A emissão aceita os termos do Let’s Encrypt. O instalador pode atualizar e reiniciar apenas o Painel Web SSH.'
    else
        printf 'Ativar Nginx HTTPS para %s:%s, restrito ao IP %s?\n' "$host" "$port" "$admin"
    fi
    IFS= read -r -p 'Confirmar [s/N]? ' answer || return 1
    [[ $answer == [sS] ]] || return 0

    [[ ! -L /etc/vps-manager && ! -L $base && ! -L /etc/vps-manager/.webpanel-nginx.lock ]] || return 1
    exec {lock}>/etc/vps-manager/.webpanel-nginx.lock || return 1
    flock -n "$lock" || { echo 'Outra configuração do Nginx está em curso.'; return 1; }

    if (("${#packages[@]}")); then apt-get update && apt-get install -y "${packages[@]}" || return 1; fi
    [[ -d $conf && ! -L $conf ]] && nginx -t || return 1
    if ! systemctl is-active --quiet nginx.service; then
        systemctl start nginx.service || return 1
    fi
    file="$conf/vps-manager-webpanel-$mode.conf"
    marker="# vps-manager-webpanel $mode $host"
    [[ ! -L $file ]] || return 1
    if [[ -e $file ]]; then
        [[ -f $file ]] && grep -Fxq "$marker" "$file" ||
            { echo 'Já existe configuração para outro endereço. Não foi sobrescrita.'; return 1; }
        had_file=1
    fi

    install -d -m 0755 "$base" || return 1
    stage=$(mktemp -d "$base/.stage.XXXXXXXX") || return 1
    if (( had_file )); then cp -- "$file" "$stage/before.conf" || { rm -rf -- "$stage"; return 1; }; fi
    cleanup() {
        if (( touched && ! ok )); then
            if (( had_file )); then
                vps_wp_replace "$stage/before.conf" "$file" 0644 || echo 'Falha ao repor o arquivo dedicado.' >&2
            else
                rm -f -- "$file"
            fi
            nginx -t && systemctl reload nginx.service || echo 'Verifique o Nginx: falha ao aplicar a restauração.' >&2
        fi
        if (( created_ip_cert && ! ok )); then rm -f -- "$cert" "$key"; fi
        rm -rf -- "$stage"
    }
    trap cleanup EXIT
    trap 'exit 1' INT TERM HUP
    dir="$base/$mode"
    [[ ! -L $dir ]] && install -d -m 0755 "$dir" || return 1

    if [[ $mode == domain ]]; then
        if [[ $validation == manual81 ]]; then
            # Emissão independente: a configuração anterior fica ativa enquanto o operador publica o TXT.
            cert_name="vps-ssh-$host-dns"
            vps_wp_nginx_issue_manual "$host" "$cert_name" || return 1
        else
            install -d -m 0755 "$dir/acme/.well-known/acme-challenge" || return 1
            { printf '%s\n' "$marker"; vps_wp_nginx_config acme "$host" "$port" "$admin" "$backend" "$dir/acme" '' ''; } > "$stage/site.conf"
            touched=1
            vps_wp_replace "$stage/site.conf" "$file" 0644 && vps_wp_nginx_reload "$file" || return 1
            cert_name="vps-ssh-$host"
            certbot certonly --webroot -w "$dir/acme" --cert-name "$cert_name" -d "$host" \
                --non-interactive --agree-tos --register-unsafely-without-email --keep-until-expiring \
                --deploy-hook 'nginx -t -q && systemctl reload nginx.service' || return 1
        fi
        cert="/etc/letsencrypt/live/$cert_name/fullchain.pem"
        key="/etc/letsencrypt/live/$cert_name/privkey.pem"
        vps_wp_nginx_identity "$stage" "$dir" "$backend" || return 1
    else
        cert="$dir/$host.crt"; key="$dir/$host.key"
        [[ ! -L $cert && ! -L $key ]] || return 1
        if [[ ! -f $cert || ! -f $key ]]; then
            [[ ! -e $cert && ! -e $key ]] || return 1
            openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 365 \
                -subj "/CN=$host" -addext "subjectAltName=IP:$host" \
                -addext 'basicConstraints=critical,CA:FALSE' -addext 'extendedKeyUsage=serverAuth' \
                -keyout "$stage/ip.key" -out "$stage/ip.crt" 2>"$stage/openssl.log" || return 1
            created_ip_cert=1
            vps_wp_replace "$stage/ip.key" "$key" 0600 &&
                vps_wp_replace "$stage/ip.crt" "$cert" 0644 || return 1
        fi
    fi
    [[ -r $cert && -r $key ]] || return 1

    { printf '%s\n' "$marker"; vps_wp_nginx_config "$mode" "$host" "$port" "$admin" "$backend" "$dir/acme" "$cert" "$key" "$dir/identity.conf" "$validation"; } > "$stage/site.conf" || return 1
    touched=1
    vps_wp_replace "$stage/site.conf" "$file" 0644 && vps_wp_nginx_reload "$file" || return 1
    for attempt in {1..5}; do
        if vps_wp_nginx_probes "$mode" "$host" "$port" "$cert" 2>/dev/null &&
           { [[ $validation != manual81 ]] || vps_wp_nginx_probe_http81 "$host" 2>/dev/null; }; then
            ok=1
            if [[ $port == 443 ]]; then printf 'HTTPS verificado na VPS: https://%s\n' "$host"
            else printf 'HTTPS verificado na VPS: https://%s:%s\n' "$host" "$port"; fi
            if [[ $mode == ip ]]; then printf 'Acesso restrito ao seu IP: %s.\n' "$admin"
            else echo 'Acesso de qualquer rede com usuário e senha do painel.'; fi
            if [[ $validation == manual81 ]]; then
                echo 'HTTP 81 confirmado. O site do painel não usa a 80.'
                printf 'Renovação manual: sudo certbot certonly --manual --preferred-challenges dns --cert-name %s -d %s\n' "$cert_name" "$host"
                echo 'Após renovar, valide e recarregue o Nginx. Confira separadamente os certificados de outros serviços.'
            fi
            [[ $mode != ip ]] || printf 'Certificado público para confiar no dispositivo: %s (nunca copie a chave).\n' "$cert"
            return 0
        fi
        sleep 1
    done
    echo 'Não foi possível confirmar HTTPS e login. Restaurando o site anterior.'
    return 1
)

vps_wp_nginx_menu() {
    local choice VMT_SCREEN=webpanel VMT_SUBMENU=1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    while true; do
        clear 2>/dev/null || :
        if declare -F vmt_submenu_open >/dev/null; then
            vmt_init
            vmt_submenu_open
            vmt_submenu_title 'HTTPS COM NGINX'
            vmt_group 'TIPO DE ACESSO' 1 'IP COM HTTPS RESTRITO' 2 'DOMÍNIO HTTPS + VALIDAÇÃO HTTP 80' 3 'HTTP 81 / HTTPS 443 (DNS MANUAL)' 0 'VOLTAR'
            vmt_prompt webpanel
        else
            printf '\nPAINEL WEB SSH / HTTPS COM NGINX\n\n[01] . IP COM HTTPS RESTRITO\n[02] . DOMÍNIO HTTPS + VALIDAÇÃO HTTP 80\n[03] . HTTP 81 / HTTPS 443 (DNS MANUAL)\n[00] . VOLTAR\nEscolha: '
        fi
        IFS= read -r choice || return 0
        if declare -F vmt_after_box_input >/dev/null; then vmt_after_box_input; fi
        case $choice in
            1|01) vps_wp_nginx_setup ip || : ;;
            2|02) vps_wp_nginx_setup domain || : ;;
            3|03) vps_wp_nginx_setup domain manual81 || : ;;
            0|00) return 0 ;;
            *) echo 'Opção inválida.' ;;
        esac
        IFS= read -r -p 'Enter para voltar...' choice || return 0
    done
}
