#!/usr/bin/env bash
# FAST DNS installer — baixa o binário + instalador, configura e sobe o serviço.
# Uso:  bash <(curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/fast-dns/setup.sh)
set -euo pipefail

REPO_RAW="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/fast-dns"
DIR=/root/slowdns
SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd -P || echo "")"

R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
info() { printf '%s[+]%s %s\n' "$G" "$N" "$*"; }
warn() { printf '%s[!]%s %s\n' "$Y" "$N" "$*"; }
die()  { printf '%s[x]%s %s\n' "$R" "$N" "$*" >&2; exit 1; }
ask()  { local a; read -r -p "$1 [$2]: " a </dev/tty || die "Entrada cancelada"; printf -v "$3" '%s' "${a:-$2}"; }

# ---------- checagens ----------
[ "$(id -u)" = 0 ] || die "Execute como root (sudo -i)."
[ "$(uname -s)" = Linux ] || die "Só funciona em Linux."
[ "$(uname -m)" = x86_64 ] || die "Este binário é amd64 (x86_64). Sua VPS é $(uname -m)."
for c in systemctl ss ip install curl; do
  command -v "$c" >/dev/null || die "Comando necessário não encontrado: $c (apt install -y curl iproute2)"
done

# ---------- arquivos ----------
fetch_files() {
  local tmp; tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN
  if [ -n "$SELF_DIR" ] && [ -f "$SELF_DIR/slowdns" ] && [ -f "$SELF_DIR/install.sh" ]; then
    info "Usando arquivos locais de $SELF_DIR"
    cp "$SELF_DIR/slowdns" "$SELF_DIR/install.sh" "$tmp/"
  else
    info "Baixando arquivos do GitHub..."
    curl -fsSL "$REPO_RAW/slowdns"   -o "$tmp/slowdns"   || die "Falha ao baixar slowdns"
    curl -fsSL "$REPO_RAW/install.sh" -o "$tmp/install.sh" || die "Falha ao baixar install.sh"
  fi
  [ -s "$tmp/slowdns" ] && [ -s "$tmp/install.sh" ] || die "Arquivos vazios."
  head -c 4 "$tmp/slowdns" | grep -q $'\x7fELF' || die "slowdns não é um binário ELF válido."

  # a reinstalação exige o serviço parado antes de trocar o binário
  if systemctl is-active --quiet slowdns.service 2>/dev/null; then
    info "Parando serviço atual para atualizar..."
    systemctl stop slowdns.service
  fi
  mkdir -p "$DIR"; chown root:root "$DIR"; chmod 700 "$DIR"
  install -o root -g root -m 0755 "$tmp/slowdns"    "$DIR/slowdns"
  install -o root -g root -m 0755 "$tmp/install.sh" "$DIR/install.sh"
}

# ---------- porta 53 ----------
free_port53() {
  local owners; owners="$(ss -H -lunp 'sport = :53' 2>/dev/null || true)"
  [ -n "$owners" ] || return 0
  if [ "$(systemctl show slowdns.service -p MainPID --value 2>/dev/null || echo 0)" != 0 ] \
     && echo "$owners" | grep -q slowdns; then return 0; fi
  if echo "$owners" | grep -q systemd-resolve; then
    warn "A porta UDP 53 está em uso pelo systemd-resolved."
    local yn; ask "Desativar só o stub DNS dele (mantém a resolução de nomes)? (s/n)" s yn
    if [[ "$yn" =~ ^[sSyY] ]]; then
      mkdir -p /etc/systemd/resolved.conf.d
      printf '[Resolve]\nDNSStubListener=no\n' > /etc/systemd/resolved.conf.d/slowdns.conf
      ln -sf /run/systemd/resolve/resolv.conf /etc/resolv.conf
      systemctl restart systemd-resolved
      sleep 1
      info "Stub do systemd-resolved desativado."
    else
      die "Libere a porta 53 e rode de novo."
    fi
  else
    echo "$owners" >&2
    die "A porta UDP 53 está em uso por outro serviço (acima). Libere e rode de novo."
  fi
}

# ---------- firewall ----------
open_firewall() {
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q 'Status: active'; then
    ufw allow 53/udp >/dev/null && info "ufw: UDP 53 liberada."
  fi
  warn "Se sua VPS tem firewall no painel do provedor, libere UDP 53 lá também."
}

# ---------- menu (comando: sdns) ----------
install_menu() {
  cat > /usr/local/bin/sdns <<'MENU'
#!/usr/bin/env bash
[ "$(id -u)" = 0 ] || { echo "Execute como root."; exit 1; }
D=/root/slowdns
while true; do
  clear
  echo "========== FAST DNS =========="
  systemctl is-active --quiet slowdns && echo "Status: ATIVO" || echo "Status: PARADO"
  echo "1) Ver chave pública"
  echo "2) Ver configuração"
  echo "3) Logs ao vivo (Ctrl+C sai)"
  echo "4) Reiniciar"
  echo "5) Parar"
  echo "6) Atualizar / reinstalar"
  echo "7) Desinstalar serviço"
  echo "0) Sair"
  read -r -p "Opção: " o
  case "$o" in
    1) cat "$D/server.pub"; read -r -p "Enter..." _ ;;
    2) grep -E '^SLOWDNS_(DOMAIN|UDP_ADDR|UPSTREAM_ADDR)' "$D/slowdns.env"; read -r -p "Enter..." _ ;;
    3) journalctl -u slowdns -f ;;
    4) systemctl restart slowdns; sleep 1; systemctl status slowdns --no-pager | head -5; read -r -p "Enter..." _ ;;
    5) systemctl stop slowdns; read -r -p "Parado. Enter..." _ ;;
    6) bash <(curl -fsSL @REPO_RAW@/setup.sh); read -r -p "Enter..." _ ;;
    7) read -r -p "Remover o serviço? (s/n): " y
       [[ "$y" =~ ^[sSyY] ]] && bash "$D/install.sh" uninstall; read -r -p "Enter..." _ ;;
    0) exit 0 ;;
  esac
done
MENU
  sed -i "s|@REPO_RAW@|$REPO_RAW|" /usr/local/bin/sdns
  chmod 755 /usr/local/bin/sdns
}

# ---------- principal ----------
clear 2>/dev/null || true
printf '%s=== Instalador FAST DNS ===%s\n\n' "$C" "$N"

fetch_files
free_port53

if [ -f "$DIR/slowdns.env" ]; then
  info "Configuração existente encontrada — reaproveitando domínio e chaves."
  bash "$DIR/install.sh" install
else
  DOMAIN=""
  while [ -z "$DOMAIN" ]; do
    ask "Domínio NS (ex: dns.seudominio.com)" "" DOMAIN
    DOMAIN="${DOMAIN%.}"
    [[ "$DOMAIN" =~ ^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}$ ]] || { warn "Domínio inválido."; DOMAIN=""; }
  done
  SSHP="$(ss -H -tlnp 2>/dev/null | awk '/sshd/ {n=split($4,a,":"); print a[n]; exit}')"
  ask "Destino do túnel (SSH)" "127.0.0.1:${SSHP:-22}" UPSTREAM
  ask "Listener IP (auto = IPv4+IPv6)" auto LISTEN
  printf '%s\n%s\n%s\n%s\n' "$LISTEN" 53 "$DOMAIN" "$UPSTREAM" | bash "$DIR/install.sh" install
fi

open_firewall
install_menu

IP="$(curl -4 -fsS --max-time 5 https://api.ipify.org 2>/dev/null || ip -4 route get 1.1.1.1 | awk '{print $7; exit}')"
DOM="$(grep '^SLOWDNS_DOMAIN=' "$DIR/slowdns.env" | cut -d'"' -f2)"
printf '\n%s=========== PRONTO ===========%s\n' "$G" "$N"
echo "IP da VPS     : $IP"
echo "Domínio NS    : $DOM"
echo "Chave pública : $(cat "$DIR/server.pub")"
echo
echo "No seu DNS (ex: Cloudflare, nuvem cinza/DNS only):"
echo "  A   ns1  ->  $IP"
echo "  NS  ${DOM%%.*}  ->  ns1.${DOM#*.}"
echo
echo "Menu de gerenciamento: digite  sdns"
