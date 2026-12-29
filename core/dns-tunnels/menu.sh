#!/usr/bin/env bash
# Gerenciador independente de túneis DNS: VayDNS, Slipstream e Soar.
set -Eeuo pipefail
umask 077
PATH=/usr/local/go/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ROOT=/etc/vps-manager/dns-tunnels
BIN=/usr/local/bin
GO_ENV=auto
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
  local proto=$1 port=$2
  ! { if [[ $proto == udp ]]; then ss -H -lun; else ss -H -ltn; fi; } | awk -v p=":$port" '$5 ~ (p"$") {found=1} END{exit !found}'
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
  local d dir="$ROOT/soar" unit
  d=$(prompt_domain) || return 1
  [[ ! -e /etc/systemd/system/vps-manager-soar.service ]] || { die "Soar já está configurado."; return 1; }
  if ! port_free udp 53; then die "UDP 53 ocupada. Nenhum serviço existente será interrompido."; return 1; fi
  deps
  install -d -m 0700 "$dir"
  GOBIN="$BIN" GOTOOLCHAIN="$GO_ENV" go install "github.com/getlantern/soar/cmd/soar-server@$SOAR_COMMIT" || return 1
  (umask 077; "$BIN/soar-server" keygen | awk '$1=="private"{print $2}' >"$dir/server.key")
  [[ -s "$dir/server.key" ]] || { die "Não foi possível gerar a chave Soar."; return 1; }
  chmod 0600 "$dir/server.key"
  "$BIN/soar-server" pubkey "$dir/server.key" >"$dir/server.pub"
  chmod 0644 "$dir/server.pub"
  printf '%s\n' "$d" >"$dir/domain"
  cat >/etc/systemd/system/vps-manager-soar.service <<EOF
[Unit]
Description=VPS-MANAGER Soar DNS multipath para SSH (experimental)
After=network-online.target ssh.service sshd.service
Wants=network-online.target
[Service]
Type=simple
DynamicUser=yes
LoadCredential=server.key:$dir/server.key
ExecStart=$BIN/soar-server -zone $d -key-file \${CREDENTIALS_DIRECTORY}/server.key -listen :53 -allow-ports 22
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
  printf '\nSoar experimental instalado. Chave pública:\n'
  cat "$dir/server.pub"
  printf '\nDelegue %s para o nameserver do seu IP público.\n' "$d"
  printf 'Por segurança, Soar não habilita destinos privados; use o IP público do servidor como destino SSH na configuração do cliente.\n'
  systemctl enable --now vps-manager-soar.service
}
show_status(){
  for s in vaydns slipstream soar; do
    printf '\n%-12s ' "$s"
    systemctl is-active "vps-manager-$s.service" 2>/dev/null || true
    [[ -f "$ROOT/$s/domain" ]] && printf '  domínio: %s\n' "$(cat "$ROOT/$s/domain")"
  done
}
manage(){
  local which=$1 action=$2 service="vps-manager-$1.service"
  case "$which" in vaydns|slipstream|soar) ;; *) die "Módulo inválido."; return 1;; esac
  case "$action" in
    start) systemctl enable --now "$service";;
    stop) systemctl disable --now "$service";;
    restart) systemctl restart "$service";;
    logs) journalctl -u "$service" -n 80 --no-pager;;
    sha) [[ -x "$BIN/$which-server" ]] && sha256sum "$BIN/$which-server" || die "Binário não encontrado.";;
    remove)
      read -r -p "Remover $which e seus arquivos/chaves? [s/N] " a
      [[ $a == [sS] ]] || return 0
      systemctl disable --now "$service" 2>/dev/null || true
      rm -f "/etc/systemd/system/$service"
      rm -rf "$ROOT/$which"
      rm -f "$BIN/$which-server"
      systemctl daemon-reload
      ;;
    *) die "Ação inválida.";;
  esac
}
menu(){
  need_root
  local op mod action
  while :; do
    clear 2>/dev/null || true
    printf '\n╔══════════════════════════════════════════════╗\n'
    printf '║       TÚNEIS DNS • VPS-MANAGER               ║\n'
    printf '╠══════════════════════════════════════════════╣\n'
    printf '║ [01] INSTALAR VayDNS + SSH                   ║\n'
    printf '║ [02] INSTALAR Slipstream + SSH               ║\n'
    printf '║ [03] INSTALAR Soar + SSH (EXPERIMENTAL)      ║\n'
    printf '║ [04] STATUS DOS TRÊS MÓDULOS                 ║\n'
    printf '║ [05] GERENCIAR / REMOVER MÓDULO              ║\n'
    printf '║ [00] VOLTAR                                  ║\n'
    printf '╚══════════════════════════════════════════════╝\n'
    read -r -p 'Opção: ' op || return 0
    case "$op" in
      1|01) install_vaydns;;
      2|02) install_slipstream;;
      3|03) install_soar;;
      4|04) show_status;;
      5|05)
        read -r -p 'Módulo (vaydns/slipstream/soar): ' mod
        read -r -p 'Ação (start/stop/restart/logs/sha/remove): ' action
        manage "$mod" "$action";;
      0|00) return 0;;
      *) printf 'Opção inválida.\n';;
    esac
    read -r -p 'Enter para continuar...' _ || return 0
  done
}
menu "$@"
