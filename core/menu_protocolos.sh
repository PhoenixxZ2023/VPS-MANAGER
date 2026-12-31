#!/usr/bin/env bash
# Permite testar este submenu diretamente a partir de core/.
if ! declare -F vmt_init >/dev/null; then
    source "${BASH_SOURCE[0]%/*}/menu_theme.sh" || return 1
fi

# Limpa a tela visível, sem apagar o histórico do terminal.
vmt_protocol_clear() {
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then printf '\e[H\e[2J'; fi
}

# Atalhos que executam instaladores (e não menus) ganham uma entrada própria.
vmt_protocol_install() {
    local title=$1 VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0 selection
    vmt_init
    vmt_submenu_open
    vmt_submenu_title "$title"
    vmt_main_options 1 "$(vmt_lang 'EXECUTAR INSTALADOR' 'EJECUTAR INSTALADOR' 'RUN INSTALLER')" \
        0 "$(vmt_lang 'VOLTAR' 'VOLVER' 'BACK')"
    vmt_prompt
    IFS= read -r selection || return 1
    vmt_after_box_input
    case "$selection" in
        1|01) vmt_protocol_clear; return 0 ;;
        *) return 1 ;;
    esac
}

vmt_masterdns_lumex() (
    set -eu
    umask 077
    local cmd=/usr/local/sbin/lumex-masterdns lib=/usr/local/lib/lumex-masterdns
    local base="${REPO_BASE:-https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main}/core/masterdns"
    local arch sha tmp version
    case "$(uname -m)" in
        x86_64) arch=amd64; sha=7010dc0a42a05c389baf1fd086a3d6db7aa039d603fa32aabfb5449dbf847051 ;;
        aarch64|arm64) arch=arm64; sha=ec9d31f90abe310e2065093acb122e6fbee0bf7be4cf0fe673b5b58a0ae3b586 ;;
        *) echo "MasterDNS requer amd64 ou arm64."; return 1 ;;
    esac
    local pyhash=ddb95d6c95d654a07ddeaae072e381c006c907abbb5e752b60c88850fc93c5d0
    python3 -I -c 'import sys;sys.exit(sys.version_info < (3,8))' || { echo "Requer Python 3.8+."; return 1; }
    version=$(systemctl --version | awk 'NR==1{print $2}')
    ((version>=247)) || { echo "Requer systemd 247+."; return 1; }
    if ! printf '%s  %s\n' "$pyhash" "$cmd" "$sha" "$lib/server" | sha256sum --status -c - 2>/dev/null; then
        tmp=$(mktemp -d) || return 1
        trap 'rm -rf -- "$tmp"' EXIT
        wget -q --timeout=30 --tries=2 -O "$tmp/masterdns.py" "$base/masterdns.py" &&
        { wget -q --timeout=60 --tries=2 -O "$tmp/server" "https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/masterdns-$arch" ||
          wget -q --timeout=60 --tries=2 -O "$tmp/server" "$base/bin/masterdns-$arch"; } &&
        printf '%s  %s\n' "$pyhash" "$tmp/masterdns.py" "$sha" "$tmp/server" | sha256sum --status -c - &&
        mkdir -p "$lib" /usr/local/sbin &&
        install -m 755 "$tmp/server" "$lib/.server.$$" &&
        mv -fT "$lib/.server.$$" "$lib/server" &&
        install -m 700 "$tmp/masterdns.py" "$cmd.$$" &&
        mv -fT "$cmd.$$" "$cmd" || { echo "Falha ao obter ou validar o MasterDNS."; return 1; }
    fi
    VMT_MASTERDNS_THEME=$VMT_THEME "$cmd"
)

vmt_router_lumex() (
    set -eu
    umask 077
    local cmd=/usr/local/sbin/lumex-router tmp hash file answer
    local base="${REPO_BASE:-https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/release/6.2.0}"
    if [[ ! -x $cmd ]]; then
        read -rp "Instalar o roteador sem ativar serviços? [s/N] " answer || return 1
        [[ $answer == [sS] ]] || return 0
        tmp=$(mktemp -d) || return 1
        trap 'rm -rf -- "$tmp"' EXIT
        mkdir -p "$tmp/core/router" || return 1
        cat >"$tmp/router.sha256" <<'ROUTER620'
2002c1c45c3d200f25525a227a0f3aeea5593a49fd36faec545963abb5e72851  instalar-roteador.sh
cc73ad4411a3b8d72915d2ac2f5c7910d6fdb814f99232cfcc66f1dbcf730f13  core/router/exemplo.json
bbca8239e0025281eafa83fd13a40d3829918b097f58f8d97b0f2cbd2cba15ea  core/router/router.py
02a63ebfa3e21f91a3b603e5d77bd7b124903b4b4dc619b19f81bfffaa79ef33  core/router/gerenciar.sh
c1a7d7a751f294dc4a22fa887238b3ce63120f6ae2b04f1183a4af597a67454a  core/router/lumex-router.service
ROUTER620
        while read -r hash file; do
            wget -q --timeout=20 --tries=2 -O "$tmp/$file" "$base/$file" || { echo "Falha ao obter $file"; return 1; }
        done <"$tmp/router.sha256"
        (cd "$tmp" && sha256sum -c router.sha256 && bash instalar-roteador.sh --avulso) || return 1
    fi
    vmt_run_program router/gerenciar.sh
)

vmt_protocol_line() {
    if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then
        vmt_box_line "$1"
    else
        printf ' %s\n' "$1"
    fi
}

vmt_protocol_choice() {
    local marker yellow=
    [[ -z $VMT_WARN ]] || yellow=$'\e[1;93m'
    vmt_main_marker marker "$1" "$yellow"
    printf '%s . %s%s%s' "$marker" "$VMT_B$VMT_TEXT" "$2" "$VMT_RESET"
}

vmt_protocol_choices() {
    local i j left split=13 left_width=0 right_width=0 n cell padding head row rest cut
    local -a labels=(
        "$(vmt_lang 'VOLTAR AO MENU PRINCIPAL' 'VOLVER AL MENÚ PRINCIPAL' 'BACK TO MAIN MENU')" 'CORE MANAGER XRAY2026' 'OPENVPN'
        'HCR (1.0 / 2.0)' 'UDP CUSTOM' 'SLOWDNS / DNSTT' 'BHTTP' 'SSHWS / WEBSOCKET' 'BADVPN'
        'PHP' "$(vmt_lang 'ACELERADOR BBR' 'ACELERADOR BBR' 'BBR ACCELERATOR')"
        'ZIVPN UDP' 'HYSTERIA V1' 'SSL / TLS' 'DROPBEAR' 'WSPROXY' 'TURBO MULTIPROXY'
        'HAPROXY + XRAY' 'BHTTP V2 NATIVO (BTUN)' 'HCR FORJADO' 'HCR GAMER' 'BTUN COMPLETO (1.0.44)' 'FAST DNS' 'NEW-SLOW (HTTP CUSTOM)' 'MASTERDNS LUMEX' 'LUMEX PORTAS E DNS'
    )
    local available=$((VMT_COLS-2)) prefix=7
    if (( ${VMT_FRAME_WIDTH:-0} > 0 )); then available=$((VMT_FRAME_WIDTH-4)); fi
    # 01–13 à esquerda; 14–25 e, por último, 00 à direita.
    for (( i=1; i<=split; i++ )); do
        left=$i j=$(((i+split)%26))
        n=${#labels[left]}
        (( left_width >= n )) || left_width=$n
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
        for (( i=1; i<=split; i++ )); do
            left=$i j=$(((i+split)%26))
            printf -v padding '%*s' "$((cell-prefix-${#labels[left]}))" ''
            vmt_protocol_line "$(vmt_protocol_choice "$left" "${labels[left]}")$padding   $(vmt_protocol_choice "$j" "${labels[j]}")"
        done
    else
        for (( i=1; i<=26; i++ )); do
            left=$((i%26))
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
    vmt_protocol_line "$(vmt_protocol_choice 26 'TÚNEIS DNS (VAYDNS / SLIPSTREAM / SOAR)')"
    vmt_protocol_line "$(vmt_protocol_choice 27 'LXPROTO (PAYLOAD/SSL/BHTTP)')"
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
local -x VMT_PROTOCOL_SCREEN=1
while true; do
vmt_protocol_clear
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
# Any numbered child, including future additions, begins on a fresh screen.
[[ ! $hopt =~ ^[1-9][0-9]?$ ]] || vmt_protocol_clear
case $hopt in
1) vmt_run_program xray/core_manager.sh ;;


2) vmt_protocol_install "OPENVPN" || continue; wget -qO /tmp/setup_openvpn.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/setup_openvpn.sh && chmod +x /tmp/setup_openvpn.sh && bash /tmp/setup_openvpn.sh; read -p "Enter..." ;;
3) menu_hcr ;;
4) vmt_protocol_install "UDP CUSTOM" || continue; wget -qO /tmp/udp_custom.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/udp_custom.sh && chmod +x /tmp/udp_custom.sh && bash /tmp/udp_custom.sh ;;
5) vmt_run_program Slowdns.sh --menu ;;
6) menu_bhttp ;;
7) vmt_protocol_install "SSHWS / WEBSOCKET" || continue; wget -qO /tmp/sshws.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/sshws.sh && chmod +x /tmp/sshws.sh && bash /tmp/sshws.sh; read -p "Enter..." ;;
8) instalar_badvpn ;;
9) vmt_protocol_install "PHP" || continue; curl -sSL "https://raw.githubusercontent.com/gol/php-8.5.12-vps/main/install.sh?t=$(date +%s)" | sed '59s/[()]//g' | bash; read -p "Enter..." ;;
10) vmt_protocol_install "ACELERADOR BBR" || continue; wget -qO /tmp/Bbr.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/Bbr.sh && chmod +x /tmp/Bbr.sh && bash /tmp/Bbr.sh; read -p "Enter..." ;;
11) vmt_protocol_install "ZIVPN UDP" || continue; wget -qO /tmp/zivpn.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/zivpn.sh && chmod +x /tmp/zivpn.sh && bash /tmp/zivpn.sh ;;
12) vmt_protocol_install "HYSTERIA V1" || continue; wget -qO /tmp/hysteria.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/hysteria.sh && chmod +x /tmp/hysteria.sh && bash /tmp/hysteria.sh ;;
13) if declare -F menu_ssl >/dev/null; then menu_ssl; else
    vmt_protocol_install "SSL / TLS" || continue; wget -qO /tmp/ssl.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/ssl.sh && chmod +x /tmp/ssl.sh && bash /tmp/ssl.sh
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
25) vmt_router_lumex || read -rp "Falha ao abrir o roteador. Enter para voltar" ;;
24) vmt_masterdns_lumex || read -rp "Enter para voltar" ;;
26) vmt_run_program dns-tunnels/menu.sh || read -rp "Falha ao abrir Túneis DNS. Enter para voltar" ;;
27) vmt_run_program lxproto/menu.sh || read -rp "Falha ao abrir o LXProto. Enter para voltar" ;;

0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}
