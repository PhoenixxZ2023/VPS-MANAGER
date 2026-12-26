#!/usr/bin/env bash
# Resolver/engine configuration for an isolated, locally supplied DNSTT engine.
set -euo pipefail
export LC_ALL=C
engine=/usr/local/libexec/dragon-dnsst/dnstt-server
domain=${DRAGON_DOMAIN:-}
port=${DRAGON_PORT:-55353}
ssh_port=${DRAGON_SSH_PORT:-22}
bad() { printf '%s\n' "$1" >&2; exit 1; }
port_valid() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }
[[ ${#domain} -le 253 && $domain == *.* && $domain != .* && $domain != *. && $domain != *..* ]] ||
    bad 'Informe um domínio DNSTT válido.'
IFS=. read -r -a labels <<<"$domain"
for label in "${labels[@]}"; do
    [[ ${#label} -le 63 && $label =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ ]] ||
        bad 'Informe um domínio DNSTT válido.'
done
port_valid "$port" && (( port >= 1024 )) || bad 'Use uma porta UDP de laboratório de 1024 a 65535.'
port_valid "$ssh_port" || bad 'Informe a porta TCP local do OpenSSH.'
[[ -n ${CREDENTIALS_DIRECTORY:-} ]] || bad 'Credenciais do serviço ausentes.'
key=$CREDENTIALS_DIRECTORY/server.key
[[ -s $key && -r $key ]] || bad 'Chave privada de DNSST indisponível.'
[[ -x $engine && ! -L $engine ]] || bad 'Motor DRAGON DNSST não fornecido pelo administrador.'
[[ -r /etc/dragon-dnsst/engine.sha256 ]] ||
    bad 'Falta o SHA-256 aprovado do motor.'
IFS= read -r expected </etc/dragon-dnsst/engine.sha256 || bad 'Checksum indisponível.'
[[ $expected =~ ^[0-9a-f]{64}$ ]] || bad 'Checksum inválido.'
printf '%s  %s\n' "$expected" "$engine" | sha256sum --status -c - ||
    bad 'O motor não corresponde ao SHA-256 aprovado.'
exec "$engine" -ns "$domain" -udp "127.0.0.1:$port" -privkey-file "$key" \
    -target "127.0.0.1:$ssh_port" -mode standard
