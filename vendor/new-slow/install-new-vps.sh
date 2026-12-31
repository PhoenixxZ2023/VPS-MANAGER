#!/usr/bin/env bash
set -euo pipefail

# Preparação de VPS nova: baixa o binário x86-64 autorizado,
# instala os scripts em português e executa o instalador interativo.

INSTALL_DIR=/opt/slowdns-epro
REPO_RAW=https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/vendor/new-slow
BINARY_URL="https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/new-slow-slowdns"
BINARY_URL_FALLBACK="$REPO_RAW/slowdns"
BINARY_SHA256=4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7

INSTALL_SHA256=9fbba29251ea93e9c868bed0c5cc80ec667c74297c2c0a85633efce5472b7492
MANAGE_SHA256=86aa508753e37229c0285b60b14eb1a835be55d47d2a4d3adf0725bc896860c4

fail() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || fail "Execute como root: sudo bash $0"
[[ -r /etc/os-release ]] || fail 'Não encontrei /etc/os-release. Este instalador é para Ubuntu.'
# shellcheck disable=SC1091
. /etc/os-release
[[ "${ID:-}" == ubuntu ]] || fail "Este instalador requer Ubuntu. Sistema detectado: ${PRETTY_NAME:-desconhecido}"
[[ -d /run/systemd/system ]] || fail 'O systemd não está ativo. O serviço não será instalado.'
command -v apt-get >/dev/null 2>&1 || fail 'Não encontrei o apt-get.'

[[ "$(uname -m)" == x86_64 ]] || fail "O binário slowdns publicado é x86-64. Esta VPS usa $(uname -m)."

if [[ -e "$INSTALL_DIR" ]]; then
    [[ -d "$INSTALL_DIR" ]] || fail "$INSTALL_DIR existe, mas não é um diretório. Não foi modificado."
    [[ -z "$(find "$INSTALL_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]] ||
        fail "$INSTALL_DIR não está vazio. O conteúdo não será sobrescrito para proteger os arquivos e as chaves."
else
    install -d -o root -g root -m 0755 "$INSTALL_DIR"
fi

printf 'Instalando as ferramentas de rede necessárias...\n'
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates curl iproute2 iptables

BUILD_DIR="$(mktemp -d /var/tmp/new-slow-build.XXXXXX)"
trap 'rm -rf -- "$BUILD_DIR"' EXIT
printf 'Baixando o slowdns do repositório público e verificando o SHA-256...\n'
curl -fL --retry 3 "$BINARY_URL" -o "$BUILD_DIR/slowdns" ||
curl -fL --retry 3 "$BINARY_URL_FALLBACK" -o "$BUILD_DIR/slowdns"
printf '%s  %s\n' "$BINARY_SHA256" "$BUILD_DIR/slowdns" | sha256sum -c -
install -o root -g root -m 0755 "$BUILD_DIR/slowdns" "$INSTALL_DIR/slowdns"

printf 'Baixando os scripts do New-Slow em português...\n'
curl -fL --retry 3 "$REPO_RAW/install.sh" -o "$BUILD_DIR/install.sh"
curl -fL --retry 3 "$REPO_RAW/manage.sh" -o "$BUILD_DIR/manage.sh"
printf '%s  %s\n' "$INSTALL_SHA256" "$BUILD_DIR/install.sh" "$MANAGE_SHA256" "$BUILD_DIR/manage.sh" | sha256sum -c -
bash -n "$BUILD_DIR/install.sh"
bash -n "$BUILD_DIR/manage.sh"
install -o root -g root -m 0755 "$BUILD_DIR/install.sh" "$INSTALL_DIR/install.sh"
install -o root -g root -m 0700 "$BUILD_DIR/manage.sh" "$INSTALL_DIR/manage.sh"
chown root:root "$INSTALL_DIR" "$INSTALL_DIR/slowdns" "$INSTALL_DIR/install.sh" "$INSTALL_DIR/manage.sh"
chmod 0755 "$INSTALL_DIR" "$INSTALL_DIR/slowdns" "$INSTALL_DIR/install.sh"
chmod 0700 "$INSTALL_DIR/manage.sh"

printf '\nBinário x86-64 verificado e instalado em %s/slowdns.\n' "$INSTALL_DIR"
printf 'Agora informe os dados do serviço (IP, porta UDP, domínio e destino).\n'
printf 'Não feche esta sessão enquanto o instalador interativo estiver em execução.\n\n'
bash "$INSTALL_DIR/install.sh" install

printf '\nInstalação concluída. Abra o menu com: slow-menu\n'
