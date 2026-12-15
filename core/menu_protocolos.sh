#!/usr/bin/env bash
# Permite testar este submenu diretamente a partir de core/.
if ! declare -F vmt_init >/dev/null; then
    source "${BASH_SOURCE[0]%/*}/menu_theme.sh" || return 1
fi

menu_instaladores() {
local VMT_SCREEN=protocolos hopt
while true; do
clear
vmt_init
vmt_header "$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')"
vmt_snapshot
vmt_connections
vmt_group "$(vmt_lang 'TÚNEIS E PROXIES' 'TÚNELES Y PROXIES' 'TUNNELS & PROXIES')" \
    1 'CORE MANAGER · XRAY2026' 3 'HCR (1.0 / 2.0)' 6 'BHTTP' 7 'SSHWS / WEBSOCKET' \
    15 'WSPROXY' 16 'TURBO MULTIPROXY' 17 'HAPROXY + XRAY' 18 'BHTTP V2 NATIVO (BTUN)' \
    19 'HCR FORJADO' 20 'HCR GAMER' 21 'BTUN COMPLETO (1.0.44)'
vmt_group "$(vmt_lang 'REDE E VPN' 'RED Y VPN' 'NETWORK & VPN')" \
    2 'OPENVPN' 4 'UDP CUSTOM' 5 'SLOWDNS / DNSTT' 8 'BADVPN' 11 'ZIVPN UDP' 12 'HYSTERIA V1'
vmt_group "$(vmt_lang 'SUPORTE' 'SOPORTE' 'SUPPORT')" \
    9 'PHP' 10 "$(vmt_lang 'ACELERADOR BBR' 'ACELERADOR BBR' 'BBR ACCELERATOR')" 13 'SSL / TLS' 14 'DROPBEAR'
vmt_group "$(vmt_lang 'NAVEGAÇÃO' 'NAVEGACIÓN' 'NAVIGATION')" \
    0 "$(vmt_lang 'VOLTAR AO MENU PRINCIPAL' 'VOLVER AL MENÚ PRINCIPAL' 'BACK TO MAIN MENU')"
vmt_prompt
IFS= read -r hopt || return 0
case $hopt in
1) bash /etc/vps-manager/core/xray/core_manager.sh ;;


2) clear; wget -qO /tmp/setup_openvpn.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/setup_openvpn.sh && chmod +x /tmp/setup_openvpn.sh && bash /tmp/setup_openvpn.sh; read -p "Enter..." ;;
3) menu_hcr ;;
4) clear; wget -qO /tmp/udp_custom.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/udp_custom.sh && chmod +x /tmp/udp_custom.sh && bash /tmp/udp_custom.sh ;;
5) clear; wget -qO /tmp/Slowdns.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/Slowdns.sh && chmod +x /tmp/Slowdns.sh && bash /tmp/Slowdns.sh ;;
6) menu_bhttp ;;
#7) clear; wget -qO /tmp/sshws.sh https://raw.githubusercontent.com/rogellevi/VPS-MANAGER/main/core/sshws.sh && chmod +x /tmp/sshws.sh && bash /tmp/sshws.sh ;;
7) clear; wget -qO /tmp/sshws.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/sshws.sh && chmod +x /tmp/sshws.sh && bash /tmp/sshws.sh; read -p "Enter..." ;;
8) instalar_badvpn ;;
9) clear; curl -sSL "https://raw.githubusercontent.com/gol/php-8.5.12-vps/main/install.sh?t=$(date +%s)" | sed '59s/[()]//g' | bash; read -p "Enter..." ;;
10) clear; wget -qO /tmp/Bbr.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/Bbr.sh && chmod +x /tmp/Bbr.sh && bash /tmp/Bbr.sh; read -p "Enter..." ;;
11) clear; wget -qO /tmp/zivpn.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/zivpn.sh && chmod +x /tmp/zivpn.sh && bash /tmp/zivpn.sh ;;
12) clear; wget -qO /tmp/hysteria.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/hysteria.sh && chmod +x /tmp/hysteria.sh && bash /tmp/hysteria.sh ;;
13) if declare -F menu_ssl >/dev/null; then menu_ssl; else
    clear; wget -qO /tmp/ssl.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/ssl.sh && chmod +x /tmp/ssl.sh && bash /tmp/ssl.sh
    fi ;;
14) menu_dropbear ;;
#14) clear; echo -e "${C_YELLOW}[+] Descargando e instalando Dropbear...${C_RST}"; wget -qO /tmp/dropbear.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/dropbear.sh && chmod +x /tmp/dropbear.sh && bash /tmp/dropbear.sh ;;
15) menu_wsproxy ;;
16) bash /etc/vps-manager/core/turbo-multiproxy/menu.sh ;;
17) bash /etc/vps-manager/core/xray_manager.sh ;;
18) btun_bhttp2_menu ;;
19) hcr_turbo_lab_menu || : ;;
20) hcr_gamer_menu || : ;;
21) btun_stack_menu || : ;;

0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}
