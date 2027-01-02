#!/usr/bin/env bash
# Gerenciador independente de túneis DNS: VayDNS, Slipstream e Soar.
set -Eeuo pipefail
umask 077
PATH=/usr/local/go/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ROOT=/etc/vps-manager/dns-tunnels
BIN=/usr/local/bin
GO_ENV=auto
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
VAY_COMMIT=b63497f67c2a9d233e36f6d41c993b3752dfb2e6
SLIP_COMMIT=3e15c2d877b2a575a64ffc60da18123f6e6b259d
SOAR_COMMIT=8e947a7733796954418fbc0027d6f81ea8ec71fb

die(){ printf '\nERRO: %s\n' "$*" >&2; return 1; }
need_root(){ (( EUID == 0 )) || die "Execute como root."; }
valid_domain(){
  local d=$1 part
  [[ ${#d} -le 253 && $d == *.* && $d != *. && $d =~ ^[A-Za-z0-9.-]+$ ]] || return 1
  IFS=. read -ra parts <<< "$d"
  for part in "${parts[@]}"; do [[ $part =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]] || return 1; done
}
deps(){
  command -v systemctl >/dev/null || die "systemd não encontrado."
  command -v ss >/dev/null || die "Instale iproute2 (ss)."
  command -v curl >/dev/null || die "Instale curl."
  command -v go >/dev/null || die "Go não encontrado. Instale Go 1.25+ (VayDNS requer toolchain 1.27+)."
}
port_free(){
  local proto=$1 port=$2 sockets
  if [[ $proto == udp ]]; then sockets=$(ss -H -lun) || return 1
  else sockets=$(ss -H -ltn) || return 1
  fi
  ! awk -v p=":$port" '$4 ~ (p"$") {found=1} END{exit !found}' <<<"$sockets"
}
prompt_domain(){
  local d
  read -r -p "Domínio delegado (ex.: t.seudominio.com): " d
  valid_domain "$d" || { die "Domínio inválido."; return 1; }
  printf '%s' "$d"
}
install_vaydns(){
  local d dir="$ROOT/vaydns" tmp unit
  d=$(prompt_domain) || return 1
  if [[ -e /etc/systemd/system/vps-manager-vaydns.service ]]; then die "VayDNS já está configurado."; return 1; fi
  if ! port_free udp 53 || ! port_free tcp 53; then
    die "Porta 53 UDP/TCP ocupada. Nenhum serviço existente será interrompido. Libere-a ou use outro servidor."
    return 1
  fi
  deps
  install -d -m 0700 "$dir"
  printf 'Compilando VayDNS no commit fixo %s...\n' "$VAY_COMMIT"
  GOBIN="$BIN" GOTOOLCHAIN="$GO_ENV" go install "github.com/net2share/vaydns/vaydns-server@$VAY_COMMIT" || { rm -rf "$dir"; return 1; }
  "$BIN/vaydns-server" -gen-key -privkey-file "$dir/server.key" -pubkey-file "$dir/server.pub"
  chmod 0600 "$dir/server.key"; chmod 0644 "$dir/server.pub"
  cat >"$dir/domain" <<EOF
$d
EOF
  unit=$(mktemp)
  cat >"$unit" <<EOF
[Unit]
Description=VPS-MANAGER VayDNS para SSH
After=network-online.target ssh.service sshd.service
Wants=network-online.target
[Service]
Type=simple
DynamicUser=yes
LoadCredential=server.key:$dir/server.key
ExecStart=$BIN/vaydns-server -udp :53 -tcp :53 -privkey-file \${CREDENTIALS_DIRECTORY}/server.key -domain $d -upstream 127.0.0.1:22
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  install -m 0644 "$unit" /etc/systemd/system/vps-manager-vaydns.service; rm -f "$unit"
  systemctl daemon-reload
  printf '\nVayDNS preparado. Chave pública para o cliente:\n'
  cat "$dir/server.pub"
  printf '\nNS: tns.seudominio.com -> IP público; NS: %s -> tns.seudominio.com\n' "$d"
  printf 'VayDNS e Soar usam a porta 53 e não podem ficar ativos juntos sem um roteador DNS.\n'
  systemctl enable --now vps-manager-vaydns.service
}
install_slipstream(){
  local d dir="$ROOT/slipstream" tmp src
  d=$(prompt_domain) || return 1
  [[ ! -e /etc/systemd/system/vps-manager-slipstream.service ]] || { die "Slipstream já está configurado."; return 1; }
  port_free udp 4443 || { die "UDP 4443 ocupada."; return 1; }
  deps; command -v git >/dev/null || die "Instale git."
  install -d -m 0700 "$dir"
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN
  git -C "$tmp" init -q
  git -C "$tmp" remote add origin https://github.com/getlantern/slipstream.git
  git -C "$tmp" fetch --depth 1 origin "$SLIP_COMMIT" &&
    git -C "$tmp" checkout -q FETCH_HEAD || { die "Falha ao obter Slipstream."; return 1; }
  [[ $(git -C "$tmp" rev-parse HEAD) == "$SLIP_COMMIT" ]] || { die "Commit Slipstream não confere."; return 1; }
  (cd "$tmp" && GOTOOLCHAIN="$GO_ENV" go build -trimpath -ldflags="-s -w" -o "$BIN/slipstream-server" ./cmd/slipstream-server) || return 1
  printf '%s\n' "$d" >"$dir/domain"
  cat >/etc/systemd/system/vps-manager-slipstream.service <<EOF
[Unit]
Description=VPS-MANAGER Slipstream DNS sobre QUIC para SSH
After=network-online.target ssh.service sshd.service
Wants=network-online.target
[Service]
Type=simple
DynamicUser=yes
ExecStart=$BIN/slipstream-server --listen 0.0.0.0:4443 --target 127.0.0.1:22 --domain $d
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  printf '\nSlipstream instalado. Abra UDP 4443 e configure a delegação DNS do domínio %s.\n' "$d"
  printf 'Cliente: servidor IP:4443; domínio: %s; encaminhamento SSH local 127.0.0.1:22.\n' "$d"
  systemctl enable --now vps-manager-slipstream.service
  trap - RETURN; rm -rf "$tmp"
}
install_soar(){
  local d ssh_ip dir="$ROOT/soar" tmp
  d=$(prompt_domain) || return 1
  [[ ! -e /etc/systemd/system/vps-manager-soar.service ]] || { die "Soar já está configurado."; return 1; }
  if ! port_free udp 53; then die "UDP 53 ocupada. Nenhum serviço existente será interrompido."; return 1; fi
  read -r -p "IPv4 público do SSH deste servidor: " ssh_ip
  python3 - "$ssh_ip" <<'PY' || { die "Informe um IPv4 público válido."; return 1; }
import ipaddress,sys
try:
    ip=ipaddress.ip_address(sys.argv[1])
    raise SystemExit(0 if ip.version==4 and ip.is_global else 1)
except ValueError:
    raise SystemExit(1)
PY
  deps; command -v git >/dev/null || die "Instale git."
  install -d -m 0700 "$dir"
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN
  git -C "$tmp" init -q
  git -C "$tmp" remote add origin https://github.com/getlantern/soar.git
  git -C "$tmp" fetch --depth 1 origin "$SOAR_COMMIT" &&
    git -C "$tmp" checkout -q FETCH_HEAD || { die "Falha ao obter Soar."; return 1; }
  [[ $(git -C "$tmp" rev-parse HEAD) == "$SOAR_COMMIT" ]] || { die "Commit Soar não confere."; return 1; }
  local patch_file="$SCRIPT_DIR/patches/soar-ssh-only.patch"
  [[ -f $patch_file ]] || patch_file=$(find "$SCRIPT_DIR" -maxdepth 1 -type f -name '*-soar-ssh-only.patch' -print -quit)
  [[ -n $patch_file && -f $patch_file ]] || { die "Patch de restrição SSH não encontrado."; return 1; }
  git -C "$tmp" apply "$patch_file" || { die "Patch de restrição SSH não aplicou."; return 1; }
  (cd "$tmp" && GOTOOLCHAIN="$GO_ENV" go build -trimpath -ldflags="-s -w" -o "$BIN/soar-server" ./cmd/soar-server) || return 1
  (umask 077; "$BIN/soar-server" keygen | awk '$1=="private"{print $2}' >"$dir/server.key")
  [[ -s "$dir/server.key" ]] || { die "Não foi possível gerar a chave Soar."; return 1; }
  chmod 0600 "$dir/server.key"
  "$BIN/soar-server" pubkey "$dir/server.key" >"$dir/server.pub"
  chmod 0644 "$dir/server.pub"
  printf '%s\n' "$d" >"$dir/domain"
  printf '%s\n' "$ssh_ip" >"$dir/ssh-ip"
  cat >/etc/systemd/system/vps-manager-soar.service <<EOF
[Unit]
Description=VPS-MANAGER Soar DNS multipath para SSH
After=network-online.target ssh.service sshd.service
Wants=network-online.target
[Service]
Type=simple
DynamicUser=yes
LoadCredential=server.key:$dir/server.key
ExecStart=$BIN/soar-server -zone $d -key-file \${CREDENTIALS_DIRECTORY}/server.key -listen :53 -allow-ports 22 -ssh-target $ssh_ip
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  printf '\nSoar instalado. Chave pública:\n'
  cat "$dir/server.pub"
  printf '\nDelegue %s para o nameserver do IP público. Destino SSH permitido: %s:22.\n' "$d" "$ssh_ip"
  printf 'O binário foi compilado com allowlist de um único IP e TCP/22; destinos privados são bloqueados.\n'
  systemctl enable --now vps-manager-soar.service
  trap - RETURN; rm -rf "$tmp"
}

status_tuneis(){
  local svc estado rotulo
  for svc in vaydns slipstream soar; do
    case "$svc" in
      vaydns) rotulo='VAYDNS' ;; slipstream) rotulo='SLIPSTREAM' ;; soar) rotulo='SOAR' ;;
    esac
    if [[ -e /etc/systemd/system/vps-manager-$svc.service ]]; then
      estado=$(systemctl is-active "vps-manager-$svc.service" 2>/dev/null || true)
      printf '%s: %s\n' "$rotulo" "${estado:-desconhecido}"
    else
      printf '%s: nao instalado\n' "$rotulo"
    fi
  done
}

menu_tuneis_dns(){
  local VMT_SCREEN=dns-tunnels VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
  local VMT_THEME VMT_COLS VMT_A VMT_B VMT_D VMT_OK VMT_WARN VMT_RESET VMT_TEXT VMT_LINE
  local opcao linha
  need_root || return 1
  while true; do
    if declare -F vmt_init >/dev/null; then
      if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
      vmt_init
      vmt_submenu_open
      vmt_submenu_title 'TÚNEIS DNS (VAYDNS / SLIPSTREAM / SOAR)'
      if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
      while IFS= read -r linha; do vmt_submenu_info "$linha"; done < <(status_tuneis)
      vmt_submenu_choice 01 'INSTALAR VAYDNS (UDP/TCP 53)'
      vmt_submenu_choice 02 'INSTALAR SLIPSTREAM (QUIC/UDP 4443)'
      vmt_submenu_choice 03 'INSTALAR SOAR (UDP 53)'
      vmt_submenu_choice 00 'VOLTAR'
      vmt_prompt
      IFS= read -r opcao || return 0
      vmt_after_box_input
    else
      printf '\nTÚNEIS DNS (VAYDNS / SLIPSTREAM / SOAR)\n'
      status_tuneis
      printf '\n[01] Instalar VayDNS\n[02] Instalar Slipstream\n[03] Instalar Soar\n[00] Voltar\n\n'
      read -r -p 'Digite a opcao: ' opcao || return 0
    fi
    case "$opcao" in
      1|01) install_vaydns || true ;;
      2|02) install_slipstream || true ;;
      3|03) install_soar || true ;;
      0|00) return 0 ;;
      *) printf 'Opcao invalida.\n' ;;
    esac
    read -r -p 'Enter para continuar...' _ || return 0
  done
}

# O VPS-MANAGER executa este submenu via source (vmt_run_program),
# entao o menu abre direto, sem guarda de BASH_SOURCE.
menu_tuneis_dns
