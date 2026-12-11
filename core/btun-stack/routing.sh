#!/usr/bin/env bash
# Gera o aplicador de rotas. Nada muda ao carregar este módulo.
btun_stack_render_routing() {
    cat <<'ROUTE'
#!/usr/bin/env bash
set -euo pipefail
tun=vpsbtun21
table=vps_manager_btun21
subnet=10.89.77.0/24
marker=/run/vps-manager-btun21/roteamento-ativo
case "${1:-}" in
  stop)
    if [[ -f $marker && ! -L $marker ]]; then
      if nft list table ip "$table" >/dev/null 2>&1; then nft delete table ip "$table"; fi
      rm -- "$marker"
    fi
    exit 0 ;;
  start) ;;
  *) exit 2 ;;
esac
if nft list table ip "$table" >/dev/null 2>&1 || [[ -e $marker ]]; then
  echo "Já existe uma tabela nftables ou marcador com o nome do BTUN." >&2; exit 1
fi
[[ $(cat /proc/sys/net/ipv4/ip_forward) == 1 ]] ||
  { echo "Roteamento IPv4 não está ativo na VPS. Nenhum sysctl foi alterado." >&2; exit 1; }
wan=$(ip -4 route show default | awk '/^default/ {for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
[[ $wan =~ ^[A-Za-z0-9_.-]{1,15}$ && $wan != "$tun" ]] ||
  { echo "Interface IPv4 de saída não identificada." >&2; exit 1; }
for _ in {1..50}; do ip link show "$tun" >/dev/null 2>&1 && break; sleep .1; done
ip link show "$tun" >/dev/null 2>&1
ip -j -4 route show table all | python3 -c '
import ipaddress,json,sys
wanted=ipaddress.ip_network(sys.argv[1])
for row in json.load(sys.stdin):
    dst=row.get("dst","default")
    if dst=="default" or row.get("dev")==sys.argv[2]: continue
    try: network=ipaddress.ip_network(dst,strict=False)
    except ValueError: continue
    if network.version==4 and network.overlaps(wanted):
        sys.exit("Sub-rede BTUN já em uso: "+dst)
' "$subnet" "$tun"
install -d -m 0700 -- "${marker%/*}"
umask 077
nft -f - <<RULES
table ip $table {
 chain protected_input {
  type filter hook input priority -15; policy accept;
  iifname "$tun" drop
 }
 chain protected_forward {
  type filter hook forward priority -15; policy accept;
  iifname "$tun" ip saddr != $subnet drop
  iifname "$tun" ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/4, 240.0.0.0/4 } drop
  iifname "$tun" oifname != "$wan" drop
  oifname "$tun" ct state != { established, related } drop
 }
 chain egress_nat {
  type nat hook postrouting priority 100; policy accept;
  iifname "$tun" oifname "$wan" ip saddr $subnet masquerade
 }
}
RULES
trap 'nft delete table ip "$table"; rm -f -- "$marker"' ERR
: > "$marker"
ip address replace 10.89.77.1/24 dev "$tun"
ip link set dev "$tun" mtu 1400 up
trap - ERR
ROUTE
}
