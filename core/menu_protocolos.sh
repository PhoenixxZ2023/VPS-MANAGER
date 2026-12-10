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
    protocolo_opcao 19 "🚀 HCR TURBO (LABORATÓRIO LOCAL)"
echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    protocolo_opcao  0 "🔙 ${TP[Volver al Menú Principal]:-Volver al Menú Principal}"
echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
read -p "${T[Seleccione una opción]:-Seleccione una opción}: " hopt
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

0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}

# Edição local de laboratório: não instala unidade nem executa o arquivo do ZIP.
hcr_turbo_lab_menu() (
    set -o pipefail
    local dest=/etc/vps-manager/hcr-turbo-lab
    local pinned=953cebf4d5af138cf258f2021f3577e565c00f51d971f84902f9d271f8955329
    local choice zip tmp arch got
    echo 'HCR TURBO • LABORATÓRIO LOCAL'
    [[ -f $dest/hcr-turbo ]] && echo 'BINÁRIO LOCAL INSTALADO.'
    echo '1. INSTALAR VIA ZIP LOCAL'
    echo '0. VOLTAR'
    IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
    [[ $choice == 1 ]] || return 0
    if [[ -e $dest || -L $dest ]]; then
        echo 'DESTINO JÁ EXISTE. NADA FOI SOBRESCRITO.'
        read -r -p 'ENTER PARA VOLTAR...' choice || :
        return 1
    fi
    case "$(uname -m)" in
        x86_64) arch=amd64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) echo 'ARQUITETURA NÃO SUPORTADA.'; return 1 ;;
    esac
    IFS= read -r -p 'CAMINHO DO ZIP HCR-TURBO-0.1.0-lab-Linux.zip: ' zip || return 1
    if [[ ! -f $zip ]] || ! command -v unzip >/dev/null || ! command -v sha256sum >/dev/null; then
        echo 'ZIP NÃO ENCONTRADO OU FALTA UNZIP/SHA256SUM.'
        read -r -p 'ENTER PARA VOLTAR...' choice || :
        return 1
    fi
    tmp=$(mktemp -d) || return 1
    trap 'rm -f -- "$tmp/pacote.zip" "$tmp/hcr-turbo"; rmdir -- "$tmp"' EXIT
    cp -- "$zip" "$tmp/pacote.zip" || return 1
    got=$(sha256sum < "$tmp/pacote.zip") || return 1
    if [[ $got != "$pinned  -" ]]; then
        echo 'SHA-256 DO ZIP NÃO CONFERE. NADA FOI INSTALADO.'
        read -r -p 'ENTER PARA VOLTAR...' choice || :
        return 1
    fi
    unzip -p "$tmp/pacote.zip" "HCR-TURBO-Linux/bin/hcr-turbo-linux-$arch" > "$tmp/hcr-turbo" || return 1
    [[ -s $tmp/hcr-turbo ]] || return 1
    mkdir -m 0755 -- "$dest" || return 1
    if ! install -m 0755 -- "$tmp/hcr-turbo" "$dest/hcr-turbo"; then
        rm -f -- "$dest/hcr-turbo"
        rmdir -- "$dest"
        return 1
    fi
    printf 'INSTALADO EM %s/hcr-turbo\nNENHUM SERVIÇO FOI INICIADO. EDIÇÃO DE LOOPBACK.\n' "$dest"
    read -r -p 'ENTER PARA VOLTAR...' choice || :
)
