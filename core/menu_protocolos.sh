#!/usr/bin/env bash
# Permite testar este submenu diretamente a partir de core/.
if ! declare -F vmt_init >/dev/null; then
    source "${BASH_SOURCE[0]%/*}/menu_theme.sh" || return 1
fi

vmt_protocol_choices() {
    local i j left left_width=0 right_width=0 n cell padding
    local -a labels=(
        "$(vmt_lang 'VOLTAR AO MENU PRINCIPAL' 'VOLVER AL MENÚ PRINCIPAL' 'BACK TO MAIN MENU')" 'CORE MANAGER · XRAY2026' 'OPENVPN' 'HCR (1.0 / 2.0)' 'UDP CUSTOM' 'SLOWDNS / DNSTT'
        'BHTTP' 'SSHWS / WEBSOCKET' 'BADVPN' 'PHP' "$(vmt_lang 'ACELERADOR BBR' 'ACELERADOR BBR' 'BBR ACCELERATOR')"
        'ZIVPN UDP' 'HYSTERIA V1' 'SSL / TLS' 'DROPBEAR' 'WSPROXY' 'TURBO MULTIPROXY'
        'HAPROXY + XRAY' 'BHTTP V2 NATIVO (BTUN)' 'HCR FORJADO' 'HCR GAMER' 'BTUN COMPLETO (1.0.44)'
    )
    for (( i=1; i<=11; i++ )); do
        left=$((i%11)) j=$((i+10))
        n=${#labels[left]}
        (( left_width >= n )) || left_width=$n
        n=${#labels[j]}
        (( right_width >= n )) || right_width=$n
    done
    # Measure labels (not ANSI bytes), keeping one spare column after the right option.
    cell=$((VMT_COLS/2-2))
    (( cell <= 36 )) || cell=36
    (( cell >= left_width+5 )) || cell=$((left_width+5))

    vmt_heading "$(vmt_lang 'OPÇÕES DE PROTOCOLOS' 'OPCIONES DE PROTOCOLOS' 'PROTOCOL OPTIONS')"
    if (( cell+right_width+6 < VMT_COLS )); then
        for (( i=1; i<=11; i++ )); do
            left=$((i%11)) j=$((i+10))
            padding=$((cell-4-${#labels[left]}))
            printf ' %s%2d.%s %s%s%s%*s%s│%s %s%2d.%s %s%s%s\n' \
                "$VMT_A" "$left" "$VMT_RESET" "$VMT_B$VMT_TEXT" "${labels[left]}" "$VMT_RESET" "$padding" '' \
                "$VMT_D" "$VMT_RESET" "$VMT_A" "$j" "$VMT_RESET" "$VMT_B$VMT_TEXT" "${labels[j]}" "$VMT_RESET"
        done
    else
        for (( i=1; i<=21; i++ )); do
            printf ' %s%2d.%s %s%s%s\n' "$VMT_A" "$i" "$VMT_RESET" "$VMT_B$VMT_TEXT" "${labels[i]}" "$VMT_RESET"
        done
        printf ' %s 0.%s %s%s%s\n' "$VMT_A" "$VMT_RESET" "$VMT_B$VMT_TEXT" "${labels[0]}" "$VMT_RESET"
    fi
}

menu_instaladores() {
local VMT_SCREEN=protocolos hopt
while true; do
clear
vmt_init
vmt_header "$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')"
vmt_snapshot
vmt_connections
vmt_protocol_choices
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
