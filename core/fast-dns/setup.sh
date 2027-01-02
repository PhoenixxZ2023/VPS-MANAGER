#!/usr/bin/env bash
# FAST DNS installer — baixa o binário + instalador, configura e sobe o serviço.
# Uso:  bash <(curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/fast-dns/setup.sh)
set -euo pipefail

REPO_RAW="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/fast-dns"
RELEASE_BASE="https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1"
SLOWDNS_SHA256=a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d
DIR=/root/slowdns
SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd -P || echo "")"

R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
info() { printf '%s[+]%s %s\n' "$G" "$N" "$*"; }
warn() { printf '%s[!]%s %s\n' "$Y" "$N" "$*"; }
die()  { printf '%s[x]%s %s\n' "$R" "$N" "$*" >&2; exit 1; }
ask()  { local a; read -r -p "$1 [$2]: " a </dev/tty || die "Entrada cancelada"; printf -v "$3" '%s' "${a:-$2}"; }

# ---------- checagens ----------
[ "$(id -u)" = 0 ] || die "Execute como root (sudo -i)."

# ---------- arquivos ----------
fetch_files() {
  local tmp; tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN
  if [ -n "$SELF_DIR" ] && [ -f "$SELF_DIR/slowdns" ] && [ -f "$SELF_DIR/install.sh" ]; then
    info "Usando arquivos locais de $SELF_DIR"
    cp "$SELF_DIR/slowdns" "$SELF_DIR/install.sh" "$tmp/"
  else
    info "Baixando arquivos do GitHub..."
    curl -fsSL "$RELEASE_BASE/fast-dns-slowdns" -o "$tmp/slowdns" ||
      curl -fsSL "$REPO_RAW/slowdns" -o "$tmp/slowdns" || die "Falha ao baixar slowdns"
    curl -fsSL "$REPO_RAW/install.sh" -o "$tmp/install.sh" || die "Falha ao baixar install.sh"
  fi
  [ -s "$tmp/slowdns" ] && [ -s "$tmp/install.sh" ] || die "Arquivos vazios."
  head -c 4 "$tmp/slowdns" | grep -q $'\x7fELF' || die "slowdns não é um binário ELF válido."
  printf '%s  %s\n' "$SLOWDNS_SHA256" "$tmp/slowdns" | sha256sum --status -c - || die "SHA-256 do slowdns não confere."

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
  local path=/usr/local/bin/sdns tmp
  tmp=$(mktemp /usr/local/bin/.sdns.XXXXXX) || return 1
  if ! cat > "$tmp" <<'MENU'
#!/usr/bin/env bash
[ "$(id -u)" = 0 ] || { echo "Execute como root."; exit 1; }
D=/root/slowdns
sdns_row() {
  local text=$1 color=${2:-$white}
  if (( framed )); then
    printf '%s┃%s %s%s%*s%s %s┃%s\n' "$ciano" "$reset" "$color" "$text" "$((width - 2 - ${#text}))" '' "$reset" "$ciano" "$reset"
  else
    printf '%s%s%s\n' "$color" "$text" "$reset"
  fi
}
sdns_border() {
  if (( framed )); then
    printf '%s%s%s%s%s\n' "$ciano" "$1" "$rule" "$2" "$reset"
  fi
}
sdns_manager_screen() {
  local state
  VMT_SCREEN=fast_dns VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
  if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
  vmt_init
  vmt_submenu_open
  vmt_submenu_title 'FAST DNS'
  if systemctl is-active --quiet slowdns; then state='ATIVO'; else state='PARADO'; fi
  vmt_submenu_info "STATUS: $state"
  if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
  vmt_submenu_choice 01 'VER CHAVE PÚBLICA'
  vmt_submenu_choice 02 'VER CONFIGURAÇÃO'
  vmt_submenu_choice 03 'LOGS AO VIVO (Ctrl+C para sair)'
  vmt_submenu_choice 04 'REINICIAR'
  vmt_submenu_choice 05 'PARAR'
  vmt_submenu_choice 06 'ATUALIZAR/REINSTALAR'
  vmt_submenu_choice 07 'DESINSTALAR SERVIÇO'
  vmt_submenu_choice 08 'ALTERAR DOMÍNIO NS'
  vmt_submenu_choice 09 'VER FINGERPRINT SSH'
  vmt_submenu_choice 10 'SHA-256 DO BINÁRIO'
  vmt_submenu_choice 00 'VOLTAR'
  vmt_prompt
}
sdns_screen() {
  if declare -F vmt_init >/dev/null; then sdns_manager_screen; return; fi
  # Compatibilidade com a instalação standalone, sem menu_theme.sh.
  local LC_ALL=C.UTF-8 cols=${COLUMNS:-} width rule framed=0
  local ciano='' white='' green='' muted='' red='' reset='' state color
  if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
    clear || :
    if [[ -z ${NO_COLOR:-} ]]; then
      ciano=$'\e[1;38;5;80m'; white=$'\e[38;5;255m'; green=$'\e[1;38;5;114m'
      muted=$'\e[38;5;109m'; red=$'\e[1;31m'; reset=$'\e[0m'
    fi
    if [[ ! $cols =~ ^[1-9][0-9]{0,3}$ ]]; then cols=$(tput cols 2>/dev/null) || cols=40; fi
  fi
  [[ $cols =~ ^[1-9][0-9]{0,3}$ ]] || cols=40
  (( cols >= 32 )) && framed=1
  width=$(( cols < 64 ? cols - 2 : 62 ))
  if (( framed )); then printf -v rule '%*s' "$width" ''; rule=${rule// /━}; fi
  if systemctl is-active --quiet slowdns; then state='ATIVO'; color=$green
  else state='PARADO'; color=$muted; fi
  sdns_border ┏ ┓
  sdns_row 'VPS-MANAGER  /  CIANO' "$ciano"
  sdns_row 'FAST DNS' "$white"
  sdns_row "STATUS: $state" "$color"
  sdns_border ┣ ┫
  sdns_row '[01] . VER CHAVE PÚBLICA'
  sdns_row '[02] . VER CONFIGURAÇÃO'
  if (( cols >= 42 )); then
    sdns_row '[03] . LOGS AO VIVO (Ctrl+C para sair)'
  else
    sdns_row '[03] . LOGS (Ctrl+C sai)'
  fi
  sdns_row '[04] . REINICIAR'
  sdns_row '[05] . PARAR'
  sdns_row '[06] . ATUALIZAR/REINSTALAR'
  sdns_row '[07] . DESINSTALAR SERVIÇO' "$red"
  sdns_row '[08] . ALTERAR DOMÍNIO NS'
  sdns_row '[09] . VER FINGERPRINT SSH'
  sdns_row '[10] . SHA-256 DO BINÁRIO'
  sdns_row '[00] . VOLTAR'
  sdns_border ┗ ┛
  printf '%sFAST DNS › %sEscolha uma opção: ' "$ciano" "$reset"
}
# Consultas de identidade: valores do env são dados, nunca código.
sdns_config_value() {
  [[ -f "$D/slowdns.env" && ! -L "$D/slowdns.env" ]] || return 1
  awk -v key="$1" '
    index($0, key "=") == 1 { n++; value=substr($0, length(key)+2) }
    END {
      if (n != 1 || value == "") exit 1
      if (value ~ /^"[^"]*"$/) value=substr(value,2,length(value)-2)
      print value
    }
  ' "$D/slowdns.env"
}
sdns_ssh_fingerprint() {
  local target host port keys fingerprints
  target=$(sdns_config_value SLOWDNS_UPSTREAM_ADDR) || { echo 'Destino SSH não identificado.'; return 1; }
  if [[ $target =~ ^(127\.0\.0\.1|localhost|\[::1\]):([1-9][0-9]{0,4})$ ]]; then
    host=${BASH_REMATCH[1]}; port=${BASH_REMATCH[2]}
    host=${host#\[}; host=${host%\]}
    [[ $host != localhost ]] || host=127.0.0.1
  else
    echo 'Destino SSH não local ou inválido. Consulte o fingerprint no console do servidor de destino.'
    return 1
  fi
  (( port <= 65535 )) || { echo 'Porta SSH inválida.'; return 1; }
  printf 'FINGERPRINT SHA256 DO SSH LOCAL (%s:%s)\n' "$host" "$port"
  if ! command -v ssh-keyscan >/dev/null || ! command -v ssh-keygen >/dev/null; then
    echo 'ssh-keyscan ou ssh-keygen indisponível.'; return 1
  fi
  keys=$(ssh-keyscan -T 3 -p "$port" -t ecdsa,ed25519,rsa -- "$host" 2>/dev/null) || :
  fingerprints=$(printf '%s\n' "$keys" | ssh-keygen -E sha256 -lf - 2>/dev/null) || :
  if [[ -z $fingerprints ]]; then
    echo 'Nenhuma chave SSH recebida; confirme o serviço SSH local.'
    return 1
  fi
  awk '
    $2 ~ /^SHA256:[A-Za-z0-9+\/]+$/ && length($2)==50 &&
      ($NF=="(ECDSA)" || $NF=="(ED25519)" || $NF=="(RSA)") && !seen[$2]++ {
        printf "%s %s\n", $NF, $2
        n++
      }
    END { if (!n) exit 1 }
  ' <<< "$fingerprints" || { echo 'Nenhum fingerprint SSH reconhecido.'; return 1; }
  echo 'Use no painel o fingerprint da chave SSH negociada pelo app.'
  echo 'Não confunda com a chave pública DNSTT ou o SHA-256 do binário.'
}
sdns_binary_sha256() {
  local binary hash
  binary=$(sdns_config_value SLOWDNS_BINARY) || { echo 'Binário configurado não identificado.'; return 1; }
  case "$binary" in
    slowdns|slowdns-amd64|slowdns-386|slowdns-arm|slowdns-arm64) ;;
    *) echo 'Nome do binário não reconhecido.'; return 1 ;;
  esac
  [[ -f "$D/$binary" && ! -L "$D/$binary" ]] || { echo 'Binário instalado não encontrado.'; return 1; }
  hash=$(sha256sum -- "$D/$binary") || return 1
  printf 'SHA-256 DO BINÁRIO INSTALADO (%s)\n%s\n' "$binary" "${hash%% *}"
  echo 'Este hash verifica o arquivo; não é o fingerprint para login SSH.'
}
sdns_change_domain() (
  export LC_ALL=C
  local file="$D/slowdns.env" current domain label answer backup tmp='' active=0
  local -a labels
  fail() { printf '%s\n' "$*" >&2; exit 1; }
  trap '[[ -z $tmp ]] || rm -f -- "$tmp"' EXIT
  [[ -f "$file" && ! -L "$file" ]] || fail 'Configuração original do FAST DNS não encontrada.'
  current=$(awk '
    /^SLOWDNS_DOMAIN=/ { count++; value=substr($0, index($0,"=")+1) }
    END { if (count != 1 || value == "") exit 1; print value }
  ' "$file") || fail 'SLOWDNS_DOMAIN ausente ou duplicado. Nada foi alterado.'
  current=${current#\"}; current=${current%\"}
  printf 'Domínio atual: %s\nNovo domínio delegado (Enter cancela): ' "$current"
  read -r domain && [[ -n $domain ]] || exit 0
  domain=${domain%.}; domain=${domain,,}
  [[ ${#domain} -le 253 && $domain == *.* && $domain != .* && $domain != *. && $domain != *..* ]] ||
    fail 'Domínio inválido. Informe o nome completo, sem espaços.'
  IFS=. read -r -a labels <<< "$domain"
  for label in "${labels[@]}"; do
    [[ $label =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || fail 'Domínio inválido. Nada foi alterado.'
  done
  [[ "${current,,}" != "$domain" ]] || { echo 'O domínio já está configurado.'; exit 0; }
  if systemctl is-active --quiet slowdns; then
    active=1
    echo 'A alteração reinicia o FAST DNS e pode interromper conexões ativas.'
  fi
  printf 'Trocar para %s? (s/N): ' "$domain"
  read -r answer && [[ $answer == [sS] ]] || exit 0
  backup=$(mktemp -- "$file.bak.XXXXXX") || fail 'Não foi possível criar o backup.'
  cp -p -- "$file" "$backup" || { rm -f -- "$backup"; fail 'Falha ao copiar o backup.'; }
  tmp=$(mktemp -- "$D/.slowdns.env.XXXXXX") || fail 'Não foi possível preparar a configuração.'
  cp -p -- "$backup" "$tmp" &&
    awk -v domain="$domain" '/^SLOWDNS_DOMAIN=/ { $0="SLOWDNS_DOMAIN=\"" domain "\"" } { print }' "$backup" > "$tmp" &&
    cmp -s -- "$backup" "$file" &&
    mv -fT -- "$tmp" "$file" || fail "Não foi possível salvar. Backup: $backup"
  tmp=''
  if (( active )); then
    if ! { systemctl restart slowdns && sleep 1 && systemctl is-active --quiet slowdns; }; then
      mv -fT -- "$backup" "$file" || fail "Falha ao restaurar. Backup: $backup"
      systemctl restart slowdns && systemctl is-active --quiet slowdns ||
        fail 'Domínio anterior restaurado, mas o serviço não voltou. Consulte os logs.'
      fail 'O serviço não subiu com o novo domínio. Domínio anterior restaurado.'
    fi
  else
    echo 'O FAST DNS continuou parado; a configuração vale na próxima inicialização.'
  fi
  printf 'Domínio salvo: %s\nBackup: %s\nUse o mesmo domínio no app.\n' "$domain" "$backup"
)
while true; do
  sdns_screen
  IFS= read -r o || exit 0
  if declare -F vmt_after_box_input >/dev/null; then vmt_after_box_input; fi
  case "$o" in
    1|01) cat "$D/server.pub"; read -r -p "Enter..." _ ;;
    2|02) grep -E '^SLOWDNS_(DOMAIN|UDP_ADDR|UPSTREAM_ADDR)' "$D/slowdns.env"; read -r -p "Enter..." _ ;;
    3|03) journalctl -u slowdns -f ;;
    4|04) systemctl restart slowdns; sleep 1; systemctl status slowdns --no-pager | head -5; read -r -p "Enter..." _ ;;
    5|05) systemctl stop slowdns; read -r -p "Parado. Enter..." _ ;;
    6|06) bash <(curl -fsSL @REPO_RAW@/setup.sh); read -r -p "Enter..." _ ;;
    7|07) read -r -p "Remover o serviço? (s/n): " y
       [[ "$y" =~ ^[sSyY] ]] && bash "$D/install.sh" uninstall; read -r -p "Enter..." _ ;;
    8|08) sdns_change_domain; read -r -p "Enter..." _ ;;
    9|09) sdns_ssh_fingerprint; read -r -p "Enter..." _ ;;
    10) sdns_binary_sha256; read -r -p "Enter..." _ ;;
    0|00) exit 0 ;;
  esac
done
MENU
  then
    rm -f -- "$tmp"
    return 1
  fi
  if ! sed -i "s|@REPO_RAW@|$REPO_RAW|" "$tmp" || ! chmod 755 "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if cmp -s -- "$tmp" "$path"; then
    rm -f -- "$tmp"
  elif ! mv -fT -- "$tmp" "$path"; then
    rm -f -- "$tmp"
    return 1
  fi
}

if [[ ${1:-} == --atualizar-menu ]]; then
  menu=/usr/local/bin/sdns
  [[ -f "$menu" && ! -L "$menu" && -f "$DIR/slowdns.env" ]] &&
    grep -Fxq 'D=/root/slowdns' "$menu" &&
    grep -Fq 'bash "$D/install.sh" uninstall' "$menu" ||
      die "Menu original sdns não encontrado; nenhum arquivo foi alterado."
  install_menu
  exit
fi

# ---------- principal ----------
[ "$(uname -s)" = Linux ] || die "Só funciona em Linux."
[ "$(uname -m)" = x86_64 ] || die "Este binário é amd64 (x86_64). Sua VPS é $(uname -m)."
for c in systemctl ss ip install curl; do
  command -v "$c" >/dev/null || die "Comando necessário não encontrado: $c (apt install -y curl iproute2)"
done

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
