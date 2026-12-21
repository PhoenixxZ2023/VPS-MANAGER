#!/usr/bin/env bash
# Permite testar este submenu diretamente a partir de core/.
if ! declare -F vmt_init >/dev/null; then
    source "${BASH_SOURCE[0]%/*}/menu_theme.sh" || return 1
fi

vmt_protocol_line() {
    if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then
        vmt_box_line "$1"
    else
        printf ' %s\n' "$1"
    fi
}

vmt_protocol_choice() {
    printf '%s[%02d]%s . %s%s%s' "$VMT_A" "$1" "$VMT_RESET" "$VMT_B$VMT_TEXT" "$2" "$VMT_RESET"
}

vmt_protocol_choices() {
    local i j left left_width=0 right_width=0 n cell padding head row rest cut
    local -a labels=(
        "$(vmt_lang 'VOLTAR AO MENU PRINCIPAL' 'VOLVER AL MENÚ PRINCIPAL' 'BACK TO MAIN MENU')" 'CORE MANAGER XRAY2026' 'OPENVPN'
        'HCR (1.0 / 2.0)' 'UDP CUSTOM' 'SLOWDNS / DNSTT' 'BHTTP' 'SSHWS / WEBSOCKET' 'BADVPN'
        'PHP' "$(vmt_lang 'ACELERADOR BBR' 'ACELERADOR BBR' 'BBR ACCELERATOR')"
        'ZIVPN UDP' 'HYSTERIA V1' 'SSL / TLS' 'DROPBEAR' 'WSPROXY' 'TURBO MULTIPROXY'
        'HAPROXY + XRAY' 'BHTTP V2 NATIVO (BTUN)' 'HCR FORJADO' 'HCR GAMER' 'BTUN COMPLETO (1.0.44)' 'FAST DNS' 'NEW-SLOW (HTTP CUSTOM)'
    )
    local available=$((VMT_COLS-2)) prefix=7
    if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then available=$((VMT_FRAME_WIDTH-4)); fi
    for (( i=1; i<=11; i++ )); do
        left=$((i%11)) j=$((i+10))
        n=${#labels[left]}
        (( left_width >= n )) || left_width=$n
        n=${#labels[j]}
        (( right_width >= n )) || right_width=$n
    done
    for j in 22 23; do
        n=${#labels[j]}
        (( right_width >= n )) || right_width=$n
    done
    # Conte apenas as colunas visíveis: dois atalhos e três espaços.
    cell=$(( (available-3)/2 ))
    (( cell <= 36 )) || cell=36
    (( cell >= left_width+prefix )) || cell=$((left_width+prefix))
    head=$(vmt_lang 'OPÇÕES DE PROTOCOLOS' 'OPCIONES DE PROTOCOLOS' 'PROTOCOL OPTIONS')
    if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then
        vmt_box_border ┣ ┫
        vmt_protocol_line "$VMT_A$head$VMT_RESET"
    else
        vmt_heading "$head"
    fi
    if (( cell+right_width+prefix+3 <= available )); then
        for (( i=1; i<=11; i++ )); do
            left=$((i%11)) j=$((i+10))
            printf -v padding '%*s' "$((cell-prefix-${#labels[left]}))" ''
            vmt_protocol_line "$(vmt_protocol_choice "$left" "${labels[left]}")$padding   $(vmt_protocol_choice "$j" "${labels[j]}")"
        done
        printf -v padding '%*s' "$((cell+3))" ''
        for j in 22 23; do
            vmt_protocol_line "$padding$(vmt_protocol_choice "$j" "${labels[j]}")"
        done
    else
        for (( i=1; i<=24; i++ )); do
            left=$((i%24))
            rest=${labels[left]}
            row=$(vmt_protocol_choice "$left" '')
            while (( ${#rest} > available-prefix && available-prefix > 0 )); do
                cut=${rest:0:available-prefix}
                [[ $cut != *' '* ]] || cut=${cut% *}
                vmt_protocol_line "$row$VMT_B$VMT_TEXT$cut$VMT_RESET"
                rest=${rest:${#cut}}
                rest=${rest# }
                printf -v row '%*s' "$prefix" ''
            done
            vmt_protocol_line "$row$VMT_B$VMT_TEXT$rest$VMT_RESET"
        done
    fi
}

vmt_protocol_box_status() {
    local row VMT_EMBED_STATUS=1 VMT_COLS=$((VMT_FRAME_WIDTH-4))
    vmt_box_border ┣ ┫
    while IFS= read -r row; do
        [[ -z $row ]] || vmt_box_line "${row# }"
    done < <(vmt_connections)
}

menu_instaladores() {
local VMT_SCREEN=protocolos VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0 hopt title
while true; do
clear
vmt_init
VMT_FRAME_WIDTH=0
title=$(vmt_lang 'CONEXÕES E PROTOCOLOS' 'CONEXIONES Y PROTOCOLOS' 'CONNECTIONS & PROTOCOLS')
if [[ $VMT_THEME == ciano ]] && (( VMT_COLS >= 32 )); then
    VMT_FRAME_WIDTH=$((VMT_COLS-1))
    (( VMT_FRAME_WIDTH <= 72 )) || VMT_FRAME_WIDTH=72
    vmt_box_border ┏ ┓
    vmt_box_line "${VMT_A}VPS-MANAGER  /  $(vmt_theme_name "$VMT_THEME")"
    vmt_box_line "$VMT_B$VMT_TEXT$title"
else
    vmt_header "$title"
fi
vmt_snapshot
if (( VMT_FRAME_WIDTH > 0 )); then vmt_protocol_box_status; else vmt_connections; fi
vmt_protocol_choices
if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_prompt; else vmt_prompt; fi
IFS= read -r hopt || return 0
vmt_after_box_input
case $hopt in 0[0-9]) hopt=${hopt#0};; esac
case $hopt in
1) vmt_run_program xray/core_manager.sh ;;


2) clear; wget -qO /tmp/setup_openvpn.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/setup_openvpn.sh && chmod +x /tmp/setup_openvpn.sh && bash /tmp/setup_openvpn.sh; read -p "Enter..." ;;
3) menu_hcr ;;
4) clear; wget -qO /tmp/udp_custom.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/udp_custom.sh && chmod +x /tmp/udp_custom.sh && bash /tmp/udp_custom.sh ;;
5) vmt_run_program Slowdns.sh --menu ;;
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
16) vmt_run_program turbo-multiproxy/menu.sh ;;
17) vmt_run_program xray_manager.sh ;;
18) btun_bhttp2_menu ;;
19) hcr_turbo_lab_menu || : ;;
20) hcr_gamer_menu || : ;;
21) btun_stack_menu || : ;;
22) vmt_run_program fast-dns/menu.sh "${VMT_PROGRAMS[fast-dns/setup.sh]}" || : ;;
23) vmt_run_program Slowdns.sh --newslow || : ;;

0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}
