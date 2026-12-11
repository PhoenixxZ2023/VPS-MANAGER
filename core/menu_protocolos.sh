#!/usr/bin/env bash
protocolo_opcao() {
    local cor="$C_NEON_YELLOW"
    [[ $1 == 0 ]] && cor="$C_RED"
    printf '  %b%2d.%b \033[1m%s%b\n' "$cor" "$1" "$C_RST" "$2" "$C_RST"
}

menu_instaladores() {
while true; do
clear
echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}    🛠️ ${T[GESTOR DE INSTALACIONES Y PROTOCOLOS]:-GESTOR DE INSTALACIONES Y PROTOCOLOS}   ${C_NEON_BLUE} ${C_RST}"
echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    protocolo_opcao  1 "CORE MANAGER • XRAY2026"
    protocolo_opcao  2 "🌐 ${TP[Instalar OpenVPN (Web Perfiles]:-Instalar OpenVPN (Web Perfiles})"
    protocolo_opcao  3 "🚀 HCR (1.0 / 2.0)"
    protocolo_opcao  4 "🎮 ${TP[Instalar UDP Custom (Puerto]:-Instalar UDP Custom (Puerto} 25000)"
    protocolo_opcao  5 "🛸 ${TP[Instalar SlowDNS (DNSTT]:-Instalar SlowDNS (DNSTT})"
    protocolo_opcao  6 "🌐 BHTTP (v1 / v2 / DTunnel / TURBOProxy-VPN)"
    protocolo_opcao  7 "🔗 ${TP[Instalar SSHWS / Websocket]:-Instalar SSHWS / Websocket}"
    protocolo_opcao  8 "🎮 ${TP[Instalar BadVPN]:-Instalar BadVPN} (7100, 7200, 7300)"
    protocolo_opcao  9 "🐘 ${TP[Instalador PHP]:-Instalador PHP} 8.5.12"
    protocolo_opcao 10 "🚀 ${TP[Instalar Acelerador BBR]:-Instalar Acelerador BBR}"
    protocolo_opcao 11 "🛡️ ${TP[Instalar Zivpn UDP (App Zivpn]:-Instalar Zivpn UDP (App Zivpn})"
    protocolo_opcao 12 "⚡ ${TP[Instalar Hysteria v1 (QUIC Proxy]:-Instalar Hysteria v1 (QUIC Proxy})"
    protocolo_opcao 13 "🔒 ${TP[Instalar SSL / TLS (Puerto Dinámico]:-Instalar SSL / TLS (Puerto Dinámico})"
    protocolo_opcao 14 "🐻 ${TP[Instalar Dropbear (Ubuntu]:-Instalar Dropbear (Ubuntu} 20)"
    protocolo_opcao 15 "🌐 ${TP[Instalar WSProxy (WebSocket Proxy]:-Instalar WSProxy (WebSocket Proxy})"
    protocolo_opcao 16 "TURBO MULTIPROXY"
    protocolo_opcao 17 "🧩 ${TP[Motor unificado HAProxy + Xray (avanzado)]:-Motor unificado HAProxy + Xray (avanzado)}"
    protocolo_opcao 18 "🚀 BHTTP V2 NATIVO (BTUN)"
    protocolo_opcao 19 "🚀 HCR FORJADO"
    protocolo_opcao 20 "🎮 HCR GAMER"
    protocolo_opcao 21 "🌐 BTUN COMPLETO (1.0.44)"
echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    protocolo_opcao  0 "🔙 ${TP[Volver al Menú Principal]:-Volver al Menú Principal}"
echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
IFS= read -r -p "${T[Seleccione una opción]:-Seleccione una opción}: " hopt || return 0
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
