#!/usr/bin/env bash
# This menu never changes default policies, enables UFW, or resets other rules.
vps_firewall_allow_one() {
    local proto port origin network status answer
    if (( EUID != 0 )); then echo 'Execute o gestor como root.'; return 1; fi
    if ! status=$(LC_ALL=C ufw status 2>/dev/null) || [[ ${status%%$'\n'*} != 'Status: active' ]]; then
        echo 'UFW não está ativo. Nenhuma regra foi alterada. Use o firewall já gerenciado na VPS ou na nuvem.'
        return 1
    fi
    IFS= read -r -p 'Protocolo (tcp/udp): ' proto || return 1
    IFS= read -r -p 'Uma porta (1 a 65535): ' port || return 1
    IFS= read -r -p 'IP ou rede de origem autorizada: ' origin || return 1
    [[ $proto == tcp || $proto == udp ]] &&
        [[ $port =~ ^[1-9][0-9]{0,4}$ && $port -le 65535 ]] ||
        { echo 'Protocolo ou porta inválidos.'; return 1; }
    network=$(python3 -c '
import ipaddress, sys
try:
    raw=sys.argv[1]
    if "%" in raw: raise ValueError
    n=ipaddress.ip_network(raw, strict=True)
    if n.prefixlen == 0: raise ValueError
except ValueError:
    raise SystemExit(1)
print(n)
' "$origin") || { echo 'Informe um IP ou CIDR explícito; não use origem irrestrita.'; return 1; }
    printf 'Será adicionada ao UFW: %s/%s, somente de %s.\n' "$port" "$proto" "$network"
    IFS= read -r -p 'Confirmar [s/N]? ' answer || return 1
    [[ $answer == [sS] ]] || { echo 'Cancelado.'; return 0; }
    LC_ALL=C ufw allow proto "$proto" from "$network" to any port "$port" comment vps-manager
}

vps_firewall_menu() {
    local choice
    while true; do
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            printf '\nVPS-MANAGER / FIREWALL\n\n1. PERMITIR UMA PORTA POR IP OU REDE (UFW)\n2. BLOQUEIO DE TORRENTS (OPCIONAL)\n3. CONSULTAR REGRAS ATUAIS\n0. VOLTAR\n'
        )
        IFS= read -r -p 'Escolha: ' choice || return 0
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
        case "$choice" in
            1) vps_firewall_allow_one || : ;;
            2)
                if declare -F menu_torrents >/dev/null; then menu_torrents
                else echo 'Abra menussh → 8 → 12 para gerenciar o bloqueio de torrents.'; fi ;;
            3)
                command -v ufw >/dev/null && LC_ALL=C ufw status numbered
                command -v iptables >/dev/null && iptables -S
                command -v ip6tables >/dev/null && ip6tables -S
                ;;
            0) return 0 ;;
            *) echo 'Opção inválida.' ;;
        esac
        IFS= read -r -p 'Enter para voltar...' choice || return 0
    done
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then vps_firewall_menu; fi
