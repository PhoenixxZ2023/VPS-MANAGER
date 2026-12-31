#!/bin/bash
CHECKUSER_MIN_PORT=1
# Módulos da mesma revisão deste painel. O cache por conteúdo permite atualizar
# o painel sem substituir os módulos usados por outra sessão.
declare -A VMT_PROGRAMS=()
carregar_modulos() {
    local origem="$1" arquivo hash destino temporario
    local cache=/etc/vps-manager/core/menus
    mkdir -p "$cache" || return 1
    while read -r hash arquivo; do
        destino="$cache/${hash}-${arquivo##*/}"
        if ! printf '%s  %s\n' "$hash" "$destino" | sha256sum --status -c - 2>/dev/null; then
            temporario=$(mktemp "$cache/.modulo.XXXXXX") || return 1
            if [[ -n "$origem" && -f "$origem/core/$arquivo" ]]; then
                cp "$origem/core/$arquivo" "$temporario" || { rm -f "$temporario"; return 1; }
            else
                wget -q --timeout=20 --tries=2 -O "$temporario" "https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/$arquivo?t=$(date +%s)" || true
                # Cache do raw pode servir arquivo velho: se o hash nao bater,
                # busca pela API do GitHub, que nao tem esse cache.
                if ! printf '%s  %s\n' "$hash" "$temporario" | sha256sum --status -c - 2>/dev/null; then
                    wget -q --timeout=20 --tries=2 --header='Accept: application/vnd.github.raw' -O "$temporario" "https://api.github.com/repos/PhoenixxZ2023/VPS-MANAGER/contents/core/$arquivo?ref=main" || { rm -f "$temporario"; return 1; }
                fi
            fi
            if ! printf '%s  %s\n' "$hash" "$temporario" | sha256sum --status -c - || { [[ "$arquivo" != *.py && "$arquivo" != *.patch && "$arquivo" != xray/provision ]] && ! bash -n "$temporario"; }; then
                rm -f "$temporario"
                echo "Módulo incompatível: $arquivo" >&2
                return 1
            fi
            mv -f "$temporario" "$destino" || return 1
        fi
        case "$arquivo" in
            checkuser_https.py) VMT_PROGRAMS["$arquivo"]=$destino ;;
            menu_theme.sh) VMT_PROGRAMS["$arquivo"]=$destino; source "$destino" || return 1 ;;
            Slowdns.sh|hcr.sh|bhttp.sh|domain.sh|swapmemory.sh|xray/core_manager.sh|xray/botvpsmanager.sh|xray/botvpsmanager.py|xray/provision|xray/xray_accounts.py|xray_manager.sh|turbo-multiproxy/menu.sh|dtunnel/menu.sh|bhttp_menu_ui.sh|fast-dns/menu.sh|fast-dns/setup.sh|router/gerenciar.sh|dns-tunnels/menu.sh|dns-tunnels/patches/soar-ssh-only.patch|lxproto/menu.sh) VMT_PROGRAMS["$arquivo"]=$destino ;;
            *) source "$destino" || return 1 ;;
        esac
    done <<'MODULOS'
01b2da349f45b806add35d024cadfd21fa1f3f30a56bf3d42e54ae84885a0b49 checkuser_https.py
e740a6a1cb95806c4e560e17fca89430d3ca9558b898b218206c9942a521e44d menu_dropbear.sh
d1f08fa25304fa085baa5d9807d097cf1898e718abbebe1f22b87783f8b574de menu_wsproxy.sh
0307cbcc7ebfcf0da58f4320d8efef0fa86d8090ed65cf05c8abc0c722948b30 menu_checkuser.sh
31dc9ff2e9d12b7f8aaf7a371419dcc5de88d3184c37a020e5a1fc5f4de614d5 menu_theme.sh
3dc8872bc63654c595b1141f314a2e31587a185621fcfc48c92b6c0461591450 menu_lumex_checkuser.sh
4c7293110ebee3c27deec0df52237f17ad98ea2ef10138f7b5344677d5f6ab73 menu_lxproto_checkuser.sh
cf84add3d0eff854ae0c06405773bbf56a4ba2baa14c11d7cfeeb6c374ab8e74 menu_protocolos.sh
a72148354025de00a241deaa7dd781e181f9ce5728a39386516a92c1c1c60465 lxproto/menu.sh
67562bcf3ec93adcb4ef35c1cc6da14795d9f4742b3af1e0ea57ba66bbae8f44 dns-tunnels/menu.sh
139a1c7bde337b6f796b51e67438c2c22a28ca7bada0eb5212eba79ff7fcdb49 dns-tunnels/patches/soar-ssh-only.patch
03b6428cbd071a78524e9d9e30a8f83db2e9a23e604db31a336698349171f850 router/gerenciar.sh
a8ba5b06782cb7621f9f69371e291dd57b7890cc8bdba27194fb7e9e0fd9af1c Slowdns.sh
c1749aa7289662a3e9d8107253caa62f9a58d2f21b4430fdcf8162313d06abb1 fast-dns/menu.sh
0c7e24558a9e84948b7183cb59378d04b9eb48dffa720da3b192f34b0b69633a fast-dns/setup.sh
063953ddc1cad64ca43e121a892a35514b47dc5332eb55b6198588281436a8a1 btun-stack/routing.sh
ecb05587219c79b994e86fe3524891ebd6f925fc0fd975eeead0a26a6764df89 btun-stack/install.sh
26d5a2b1cbf80c552299ebae43365c6e095d91fbce3525e8384d9a7e0a070e3c btun-stack/menu.sh
70d5c9488f3644c66c6afe12195a387142b9038517af5973355427041b011801 hcr-gamer/install.sh
25fc3b39f2c8198e9b63cdc15e960a695f904814a77cef6a5203703ba2eeb611 hcr-gamer/menu.sh
a535153bf3bc6f3925fcdbbb8e8d222340f900d690fcd430295f069521446a75 hcr-turbo/install.sh
18032f2dd0650762e9207371bf418c999470ee16cac43f494fc22509ca372aac hcr-turbo/menu.sh
cdd3c7c75418f5a0ab5533d0658947a06c75dd590baf89580da96cfe9b6624c4 menu_ssh_fingerprint.sh
ce574349e2e05454888f042b3f86f0cfb59b3be03301de63f5b5720aff4b05ae btun-bhttp2.sh
e228a9a668b0bae425eaaeb99b9fa4e70466d57dbc6e7973602d4a7e2df827af menu_bhttp.sh
343fbdbece38cbfbc7c5c46764a8e9982c05d4b9b4ef55c186662419a7d26691 menu_fail2ban.sh
b0d6d4c0d3b6ece8dadc663cd681eadc9883d7a016211a2c02a5c9b48c083372 menu_torrents.sh
1be33227b0bf73d928d7303c7acc42f2a04a71c3654ca5f13cfc240fb92a24fe menu_hcr.sh
2c507e66465751783c08a1485036f6cb457f2ec0b6f5a741b826293dbbd378a5 webpanel.sh
7a491caeb5f4000c07db380358b1461c4426532098a4feeb5c7b0b4371295687 menu_webpanel_nginx.sh
2304436e8d7d31e0604a2fc8aa618e70a5d041fef6383961b568a628615ca2ef firewall.sh
a592fc11741db550afad6f730daf422f02be13dad209a3709ef79b543a8db7d7 menu_ssh_create.sh
5fabf93c858ee91122ee41f98445fcf8eaa19940a362e732bb699bc33b75571e menu_ssh_admin.sh
9926c9c2df7dec411b854e6098e2afb7fe456668521e20ee99d511991550bbfc menu_ssh_online.sh
47d149e6bac4f424da8b9213524ba3d175c30497a739581fbc0d5b627794fd70 hcr.sh
dde3faae87f13856ba0f3d80bca63e3721b34235b079d07e0582ae7e6fd92760 bhttp.sh
8c080d8bfb943992a5173480860437897aea9c0abc9f5ee7463122191c23e3b1 domain.sh
a9449bc17b04349c919fc8192d46113241c5bdc9d79bdc88357cec1e114d5d1a swapmemory.sh
f400a5bf8b5315374b61253564d1dd9d4bd70998ce0385d7980b5241999443c8 xray/core_manager.sh
ab3d95581f8d7f9b6f103063cec713bdc9bff70d7385d50c839ee5707d2cb58d xray_manager.sh
9086383173606c5e11b086761e18446bb2e9b2f0ee69fb857bcdfba4b3c5e60f turbo-multiproxy/menu.sh
3eee0ccaf4023508721de73ba0edca7a789e523ff7b2b4dec77c99c1b3969c2f dtunnel/menu.sh
c403be39885ef1cef1fe85ea27b771f0afc5a84d4ab876156d3e4f2410f5b03b bhttp_menu_ui.sh
50e97767d92202dc03e2ab33dc2b1d42bf5e7bff1a5167e576c69cb6136a2260 xray/botvpsmanager.sh
bc02628474db3f3162c2af801c299497d64d3ca253720f363b823dbeb1fad356 xray/botvpsmanager.py
2efb86f3d53207dc9a159c799bf14278e40e84969d153b9dce7934b8a9fb631f xray/provision
34ba2f29d64d15c7cce6bc5ffc7620ec8b91a3bec723bdc7ba2cde22c4950433 xray/xray_accounts.py
MODULOS
}
vmt_diagnostico_local() {
    local unit estado dados
    printf '\n%s\n' 'VPS-MANAGER  ·  DIAGNÓSTICO LOCAL' 'SISTEMA'
    uptime
    free -h
    df -h /
    printf '\n%s\n' 'SERVIÇOS'
    if command -v systemctl >/dev/null && [[ -d /run/systemd/system ]]; then
        for unit in nginx ssh lumex-server vps-webpanel lumex-checkuser-v2 lumex-lxproto-checkuser; do
            estado=$(systemctl show "$unit.service" -p LoadState -p ActiveState -p NRestarts --no-pager 2>/dev/null | paste -sd ' ' -)
            printf '%-26s %s\n' "$unit" "${estado:-indisponível}"
        done
    else
        echo 'systemd indisponível'
    fi
    printf '\n%s\n' 'PORTAS TCP LOCAIS'
    if command -v ss >/dev/null && dados=$(ss -H -ltn 2>&1) && [[ "$dados" != *"netlink"* ]]; then
        for unit in 22 80 81 443 2053 7300 8080 8443 18443 18444; do
            if awk -v p="$unit" '$4 ~ (":"p"$"){ok=1} END{exit !ok}' <<< "$dados"; then
                estado='em escuta'
            else
                estado='sem escuta'
            fi
            printf '%-6s %s\n' "$unit" "$estado"
        done
    else
        echo 'Consulta de portas indisponível'
    fi
    echo 'A escuta local não confirma acesso externo nem validade do certificado.'
}
vmt_lx1_port_state() {
    local proto=$1 port=$2 data line state recv send local_addr peer addr found=''
    command -v ss >/dev/null 2>&1 || { printf U; return; }
    data=$(ss -H -l"${proto}" 2>/dev/null) || { printf U; return; }
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        read -r state recv send local_addr peer _ <<<"$line"
        [[ ${local_addr##*:} == "$port" ]] || continue
        addr=${local_addr%:*}
        if [[ $addr == 127.* || $addr == '[::1]' || $addr == ::1 ]]; then
            found=L
        else
            found=S
            break
        fi
    done <<<"$data"
    printf '%s' "${found:-N}"
}
vmt_resumo_lumex() {
    printf 'LX1 tcp22=%s tcp80=%s tcp81=%s tcp443=%s tcp2053=%s tcp7300=%s udp53=%s\n' \
        "$(vmt_lx1_port_state t 22)" \
        "$(vmt_lx1_port_state t 80)" \
        "$(vmt_lx1_port_state t 81)" \
        "$(vmt_lx1_port_state t 443)" \
        "$(vmt_lx1_port_state t 2053)" \
        "$(vmt_lx1_port_state t 7300)" \
        "$(vmt_lx1_port_state u 53)"
}
if [[ ${1:-} == --resumo-lumex ]]; then
    vmt_resumo_lumex
    exit 0
fi
if [[ ${1:-} == --diagnostico ]]; then
    vmt_diagnostico_local
    exit 0
fi
if [[ ${1:-} == --preparar-modulos ]]; then
    carregar_modulos "${2:-}"
    exit $?
fi
if [[ ${1:-} == --preparar-checkuser-lumex ]]; then
    carregar_modulos "${2:-}" && vps_lxcu_sync install
    exit $?
fi
carregar_modulos "" || { echo "Falha ao carregar os módulos do menussh." >&2; exit 1; }
# ── i18n (es / en / pt-BR): os textos usam T/TP; com idioma "pt" mostram a tradução, senão o texto original ──
declare -A T=() TP=()
PT_B=$'\033[1m'; PT_N=$'\033[22m'
load_lang() {
    SYS_LANG=$(cat /etc/vps-manager/lang 2>/dev/null || echo "pt")
    [ "$SYS_LANG" = "${_T_LOADED:-}" ] && return 0
    T=(); TP=(); _T_LOADED="$SYS_LANG"
    [ "$SYS_LANG" = "pt" ] && [ -r /etc/vps-manager/i18n/pt-BR.tsv ] || return 0
    local k v
    while IFS=$'\t' read -r k v; do
        [ -n "$k" ] || continue
        T["$k"]="${PT_B}${v}${PT_N}"; TP["$k"]="$v"
    done < /etc/vps-manager/i18n/pt-BR.tsv
}
load_lang
# ==========================================
# VPS MANAGER  - Panel V2.1
# ==========================================
C_RST='\033[0m'; C_RED='\033[1;31m'; C_GREEN='\033[1;32m'; C_YELLOW='\033[1;33m'; C_CYAN='\033[1;36m'
C_NEON_BLUE='\033[38;5;39m'; C_NEON_GREEN='\033[38;5;46m'; C_NEON_PURPLE='\033[38;5;141m'; C_NEON_YELLOW='\033[38;5;226m'
mkdir -p /etc/vps-manager
[ ! -f /etc/vps-manager/lang ] && echo "pt" > /etc/vps-manager/lang
if [ -f /etc/os-release ]; then . /etc/os-release; UBUNTU_VERSION=$VERSION_ID; else UBUNTU_VERSION="24.04"; fi


# ==========================================
# FUNCIÓN CHECKUSER AVANZADO
# ==========================================


# ==========================================
# SUBMENÚ: HERRAMIENTAS Y SISTEMA
# ==========================================
menu_herramientas() {
while true; do
clear
load_lang
local onlineapp_running=0
systemctl is-active --quiet onlineapp.service 2>/dev/null && onlineapp_running=1
[ "$onlineapp_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -c onlineapp)" -gt 0 ] && onlineapp_running=1
local onlineapp_indicator=" 🔴 "
[ "$onlineapp_running" -gt 0 ] && onlineapp_indicator=" 🟢 "
local checkuser_running=0
systemctl is-active --quiet checkuser.service 2>/dev/null && checkuser_running=1
systemctl is-active --quiet checkuser-4g.service 2>/dev/null && checkuser_running=1
[ "$checkuser_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -cE '\.(checkuser|4gcheck)')" -gt 0 ] && checkuser_running=1
local checkuser_indicator=" 🔴 "
[ "$checkuser_running" -gt 0 ] && checkuser_indicator=" 🟢 "
if [ "$SYS_LANG" == "en" ]; then
H_TITLE="🔧 TOOLS & SYSTEM"
H_OPT1="🤝 Reseller Management (Credits)"
H_OPT2="⚙️ Domain Manager & SSL Certificates"
H_OPT3="🤖 Link Telegram Bot"
H_OPT4="🤖 Enable Auto-Start on Login"
H_OPT5="🖥️ VPS Specifications & Capacity"
H_OPT6="🛡️ Firewall Manager (Rules & Security)"
H_OPT7="📱 Manage Online App"
H_OPT8="🛡️ Advanced CheckUser Monitor"
H_OPT9="🌍 Change Language (PT/ES/EN)"
H_OPT10="💾 Virtual Memory (Swap)"
H_OPT11="🛡️ Fail2ban (Anti Brute-Force)"
H_OPT12="🚫 Block Torrents"
H_OPT0="🔙 Back to Main Menu"
H_SEL="Select an option: "
elif [ "$SYS_LANG" == "pt" ]; then
H_TITLE="🔧 ${PT_B}FERRAMENTAS E SISTEMA${PT_N}"
H_OPT1="🤝 ${PT_B}GESTÃO DE REVENDEDORES${PT_N}"
H_OPT2="⚙️ ${PT_B}GERENCIADOR DE DOMÍNIO E CERTIFICADOS SSL${PT_N}"
H_OPT3="🤖 ${PT_B}BOT OFICIAL DO TELEGRAM${PT_N}"
H_OPT4="🤖 ${PT_B}ATIVAR AUTO-INÍCIO${PT_N}"
H_OPT5="🖥️ ${PT_B}ESPECIFICAÇÕES E CAPACIDADE DA VPS${PT_N}"
H_OPT6="🛡️ ${PT_B}GERENCIADOR DE FIREWALL (REGRAS E SEGURANÇA)${PT_N}"
H_OPT7="📱 ${PT_B}ATIVAR ONLINE APP${PT_N}"
H_OPT8="🛡️ ${PT_B}CHECKUSER AVANÇADO${PT_N} "
H_OPT9="🌍 ${PT_B}ALTERAR IDIOMA (PT/ES/EN)${PT_N}"
H_OPT10="💾 ${PT_B}MEMÓRIA VIRTUAL (SWAP)${PT_N}"
H_OPT11="🛡️ ${PT_B}FAIL2BAN (ANTI FORÇA BRUTA)${PT_N}"
H_OPT12="🚫 ${PT_B}BLOQUEIO DE TORRENTS${PT_N}"
H_OPT0="🔙 ${PT_B}VOLTAR AO MENU PRINCIPAL${PT_N}"
H_SEL="${PT_B}SELECIONE UMA OPÇÃO: ${PT_N}"
else
H_TITLE="🔧 HERRAMIENTAS Y SISTEMA"
H_OPT1="🤝 Gestión de Revendedores"
H_OPT2="⚙️ Gestor de Dominio y Certificados SSL"
H_OPT3="🤖 Vincular Bot de Telegram"
H_OPT4="🤖 Activar Auto-Inicio"
H_OPT5="🖥️ Especificaciones y Capacidad del VPS"
H_OPT6="🛡️ Gestor de Firewall (Reglas y Seguridad)"
H_OPT7="📱 Activar Online App"
H_OPT8="🛡️ CheckUser Avanzado "
H_OPT9="🌍 Cambiar Idioma (PT/ES/EN)"
H_OPT10="💾 Memoria Virtual (Swap)"
H_OPT11="🛡️ Fail2ban (Anti Fuerza Bruta)"
H_OPT12="🚫 Bloqueo de Torrents"
H_OPT0="🔙 Volver al Menú Principal"
H_SEL="Seleccione una opción: "
fi
$(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          ${H_TITLE}             ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} ${H_OPT1}"
    echo -e "  ${C_NEON_YELLOW}2.${C_RST} ${H_OPT2}"
    echo -e "  ${C_NEON_YELLOW}3.${C_RST} ${H_OPT3}"
    echo -e "  ${C_NEON_YELLOW}4.${C_RST} ${H_OPT4}"
    echo -e "  ${C_NEON_YELLOW}5.${C_RST} ${H_OPT5}"
    echo -e "  ${C_NEON_YELLOW}6.${C_RST} ${H_OPT6}"
    echo -e "  ${C_NEON_YELLOW}7.${C_RST} ${H_OPT7} ${C_GREEN}${onlineapp_indicator}${C_RST}"
    echo -e "  ${C_NEON_YELLOW}8.${C_RST} ${H_OPT8} ${C_GREEN}${checkuser_indicator}${C_RST}"
    echo -e "  ${C_NEON_YELLOW}9.${C_RST} ${H_OPT9}"
    echo -e "  ${C_NEON_YELLOW}10.${C_RST}${H_OPT10}"
    echo -e "  ${C_NEON_YELLOW}11.${C_RST}${H_OPT11}"
    echo -e "  ${C_NEON_YELLOW}12.${C_RST}${H_OPT12}"
    echo -e "  ${C_NEON_YELLOW}13.${C_RST} DIAGNÓSTICO LOCAL"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_RED}0.${C_RST} ${H_OPT0}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "$H_SEL" hopt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice hopt; fi
case $hopt in
1) menu_revendedores ;;
2) menu_dominio ;;
3) menu_bot ;;
4) menu_autostart ;;
5) menu_info ;;
6) menu_firewall ;;
7) menu_onlineapp ;;
8) menu_checkuser ;;
9) menu_idioma ;;
10) menu_swap ;;
11) menu_fail2ban ;;
12) menu_torrents ;;
13) vmt_diagnostico_local; read -r -p 'Enter para voltar ' ;;
0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}

instalar_idioma_pt() {
    local base="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/i18n"
    local dir="/etc/vps-manager/i18n" tmp f
    mkdir -p "$dir"
    for f in pt-BR.tsv pt-BR.py.tsv; do
        tmp=$(mktemp) || return 1
        if wget -qO "$tmp" "$base/$f" && [ -s "$tmp" ] && awk -F'\t' 'NF!=2{bad=1} END{exit bad}' "$tmp"; then
            mv -f "$tmp" "$dir/$f"; chmod 644 "$dir/$f"
        else
            rm -f "$tmp"
        fi
    done
    [ -s "$dir/pt-BR.tsv" ]
}

menu_idioma() {
clear
$(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}   🌐 SELECIONE O IDIOMA / LANGUAGE            ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🇧🇷 Português (Brasil)"
    echo -e "  ${C_NEON_YELLOW}2.${C_RST} 🇬🇹 Español (Spanish)"
    echo -e "  ${C_NEON_YELLOW}3.${C_RST} 🇺🇸 English (Inglés)"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p " Opção / Opción / Option: " lang_opt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice lang_opt; fi
case $lang_opt in
1) if instalar_idioma_pt; then
       echo "pt" > /etc/vps-manager/lang; load_lang
       echo -e "${C_GREEN}[✔] ${PT_B}IDIOMA ALTERADO PARA PORTUGUÊS (BRASIL).${PT_N}${C_RST}"; sleep 2
   else
       echo -e "${C_RED}[!] Não foi possível baixar o pacote de idioma / No se pudo descargar el paquete de idioma / Could not download the language pack.${C_RST}"; sleep 3
   fi ;;
2) echo "es" > /etc/vps-manager/lang; load_lang; echo -e "${C_GREEN}[✔] Idioma cambiado a Español.${C_RST}"; sleep 2 ;;
3) echo "en" > /etc/vps-manager/lang; load_lang; echo -e "${C_GREEN}[✔] Language changed to English.${C_RST}"; sleep 2 ;;
*) echo -e "${C_RED}[!] Opção inválida / Opción inválida / Invalid option.${C_RST}"; sleep 2 ;;
esac
}

# ==========================================
# GESTIÓN DE SSH
# ==========================================
menu_ssh() {
local opt VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
if [[ ${SYS_LANG:-pt} == pt ]]; then
    T["VERIFICAR CONEXIONES EN VIVO"]="${PT_B}USUÁRIOS ONLINE${PT_N}"
fi
while true; do
clear
vmt_ssh_view
vmt_prompt
IFS= read -r opt || return 0
vmt_after_box_input
vmt_normalize_choice opt
case $opt in
1) vps_ssh_create || : ;;
[2-9]) vps_ssh_admin_action "$opt" || : ;;
0) break ;;
*) sleep 1 ;;
esac
done
}

menu_revendedores() {
while true; do
clear
$(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          🤝 ${T[GESTIÓN DE REVENDEDORES (BOT]:-GESTIÓN DE REVENDEDORES (BOT})     ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1${C_RST} ➔ ${T[Agregar Revendedor / Recargar Créditos]:-Agregar Revendedor / Recargar Créditos}"
    echo -e "  ${C_NEON_YELLOW}2${C_RST} ➔ ${T[Eliminar Revendedor]:-Eliminar Revendedor}"
    echo -e "  ${C_NEON_YELLOW}3${C_RST} ➔ ${T[Lista de Revendedores Activos]:-Lista de Revendedores Activos}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_RED}0${C_RST} ➔ ${T[Volver al Menú Anterior]:-Volver al Menú Anterior}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "${T[Opción]:-Opción}: " ropt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice ropt; fi
RES_FILE="/etc/vps-manager/telegram_bot/resellers.txt"
case $ropt in
1) read -p "${T[ID de Telegram del Revendedor]:-ID de Telegram del Revendedor}: " r_id; read -p "${T[Cantidad de Créditos]:-Cantidad de Créditos}: " r_cred; mkdir -p /etc/vps-manager/telegram_bot; touch $RES_FILE; sed -i "/^$r_id:/d" $RES_FILE; echo "$r_id:$r_cred" >> $RES_FILE; echo -e "${C_GREEN}[✔] ${T[Revendedor guardado]:-Revendedor guardado}.${C_RST}"; sleep 2 ;;
2) read -p "${T[ID de Telegram a eliminar]:-ID de Telegram a eliminar}: " r_id; sed -i "/^$r_id:/d" $RES_FILE; echo -e "${C_RED}[✔] ${T[Revendedor eliminado]:-Revendedor eliminado}.${C_RST}"; sleep 2 ;;
3) clear; echo -e "${C_YELLOW}📋 ${T[LISTA DE REVENDEDORES]:-LISTA DE REVENDEDORES}:${C_RST}"; if [ -f "$RES_FILE" ]; then cat "$RES_FILE" | awk -F: -v cr="${TP[Créditos]:-Créditos}" '{print " 👤 ID: "$1" -> 💰 "cr": "$2}'; else echo "${T[No hay revendedores]:-No hay revendedores}."; fi; read -p "Enter..." ;;
0) break ;;
*) sleep 1 ;;
esac
done
}

# ==========================================
# INSTALADOR BADVPN (3 PUERTOS)
# ==========================================
instalar_badvpn() {
    clear
    $(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
        echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
        echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}      🎮 ${T[INSTALADOR BADVPN (3 PUERTOS]:-INSTALADOR BADVPN (3 PUERTOS})        ${C_NEON_BLUE} ${C_RST}"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${T[Se instalará BadVPN UDP Gateway en los puertos]:-Se instalará BadVPN UDP Gateway en los puertos}:"
        echo -e "  ${C_NEON_YELLOW}• 7100${C_RST} - BadVPN Game 1"
        echo -e "  ${C_NEON_YELLOW}• 7200${C_RST} - BadVPN Game 2"
        echo -e "  ${C_NEON_YELLOW}• 7300${C_RST} - BadVPN Game 3"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🚀 ${T[Instalar / Reinstalar BadVPN]:-Instalar / Reinstalar BadVPN}"
        echo -e "  ${C_NEON_YELLOW}2.${C_RST} ⏹️ ${T[Detener y Desinstalar BadVPN]:-Detener y Desinstalar BadVPN}"
        echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Anterior]:-Volver al Menú Anterior}"
        echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
    )
    vmt_prompt_read badvpn_opt || return 0
    if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice badvpn_opt; fi

    case $badvpn_opt in
        1)
            echo -e "${C_YELLOW}[+] ${T[Instalando dependencias]:-Instalando dependencias}...${C_RST}"
            apt update -y >/dev/null 2>&1
            apt install -y build-essential git curl >/dev/null 2>&1
            command -v cargo >/dev/null 2>&1 || { curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y >/dev/null 2>&1; }
            [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
            cd /tmp
            rm -rf badvpn-promax
            git clone https://github.com/PhoenixxZ2023/badvpn-promax.git >/dev/null 2>&1
            cd badvpn-promax
            cargo build --release >/dev/null 2>&1
            install -m 0755 target/release/badvpn-udpgw /usr/local/bin/badvpn-udpgw

            echo -e "${C_YELLOW}[+] ${T[Configurando servicios para los 3 puertos]:-Configurando servicios para los 3 puertos}...${C_RST}"
            
            for port in 7100 7200 7300; do
                cat > /etc/systemd/system/badvpn-${port}.service << EOF
[Unit]
Description=BadVPN UDPGW Port $port
After=network.target

[Service]
ExecStart=/usr/local/bin/badvpn-udpgw --listen-addr 127.0.0.1:$port --max-clients 10000 --max-connections-for-client 10
Restart=always
LimitNOFILE=120000
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
            done
            
            systemctl daemon-reload
            systemctl enable badvpn-7100 badvpn-7200 badvpn-7300 >/dev/null 2>&1
            systemctl restart badvpn-7100 badvpn-7200 badvpn-7300

            echo -e "${C_GREEN}[✔] ${T[¡BadVPN configurado y activo en puertos 7100, 7200 y]:-¡BadVPN configurado y activo en puertos 7100, 7200 y} 7300!${C_RST}"
            read -p "${T[Presione Enter para regresar]:-Presione Enter para regresar}..."
            ;;
        2)
            echo -e "${C_YELLOW}[+] ${T[Deteniendo y desinstalando BadVPN]:-Deteniendo y desinstalando BadVPN}...${C_RST}"
            for port in 7100 7200 7300; do
                systemctl stop badvpn-${port}.service 2>/dev/null
                systemctl disable badvpn-${port}.service 2>/dev/null
                rm -f /etc/systemd/system/badvpn-${port}.service
            done
            systemctl daemon-reload
            echo -e "${C_GREEN}[✔] ${T[BadVPN desinstalado correctamente]:-BadVPN desinstalado correctamente}.${C_RST}"
            read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
            ;;
        0) return ;;
        *) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
    esac
}

# ==========================================
# SUBMENÚ: GESTIÓN DE DROPBEAR (Corregido para Ubuntu 22.04)
# ==========================================


menu_onlineapp() {
clear
local is_running=0
systemctl is-active --quiet onlineapp.service 2>/dev/null && is_running=1
# Fallback a screen antiguo
[ "$is_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -c 'onlineapp')" -gt 0 ] && is_running=1

local IP=$(curl -s --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}')
$(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          📱 ${T[GESTIÓN DE ONLINE APP]:-GESTIÓN DE ONLINE APP}             ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    if [ "$is_running" -gt 0 ]; then
    echo -e "  ${T[Estado]:-Estado}: ${C_GREEN}✅ ${T[ACTIVO (systemd]:-ACTIVO (systemd})${C_RST}"
    echo -e "  URL: ${C_NEON_YELLOW}http://$IP:8888/server/online${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} ⏹️ ${T[Detener y Desinstalar Online App]:-Detener y Desinstalar Online App}"
    echo -e "  ${C_NEON_YELLOW}2.${C_RST} 🔄 ${T[Reiniciar Servicio]:-Reiniciar Servicio}"
    else
    echo -e "  ${T[Estado]:-Estado}: ${C_RED}❌ ${T[INACTIVO]:-INACTIVO}${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🚀 ${T[Instalar e Iniciar Online App]:-Instalar e Iniciar Online App}"
    fi
    echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Anterior]:-Volver al Menú Anterior}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
vmt_prompt_read opt_app || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice opt_app; fi
case $opt_app in
1)
if [ "$is_running" -gt 0 ]; then
echo -e "${C_YELLOW}[+] ${T[Deteniendo Online App]:-Deteniendo Online App}...${C_RST}"
systemctl stop onlineapp.service 2>/dev/null
systemctl disable onlineapp.service 2>/dev/null
rm -f /etc/systemd/system/onlineapp.service
systemctl daemon-reload 2>/dev/null
screen -S onlineapp -X quit 2>/dev/null
screen -wipe >/dev/null 2>&1
sed -i '/onlineapp/d' /etc/autostart 2>/dev/null
rm -rf /var/www/html/server
echo -e "${C_GREEN}[✔] ${T[Online App detenido y archivos eliminados]:-Online App detenido y archivos eliminados}.${C_RST}"
else
echo -e "${C_YELLOW}[+] ${T[Instalando e Iniciando Online App (systemd]:-Instalando e Iniciando Online App (systemd})...${C_RST}"
apt update -y >/dev/null 2>&1
apt install apache2 -y >/dev/null 2>&1
if ! grep -q "Listen 8888" /etc/apache2/ports.conf; then
sed -i "s/Listen 80/Listen 8888/g" /etc/apache2/ports.conf 2>/dev/null
sed -i "s/<VirtualHost \*:80>/<VirtualHost *:8888>/g" /etc/apache2/sites-available/000-default.conf 2>/dev/null
fi
systemctl restart apache2
mkdir -p /var/www/html/server
cat > /etc/vps-manager/onlineapp.sh << 'EOF'
#!/bin/bash
OUT_DIR="/var/www/html/server"
mkdir -p "$OUT_DIR"
fun_online() {
local ssh_count=0 vpn_count=0 drp_count=0
ssh_count=$(pgrep -f "sshd:.*priv" 2>/dev/null | wc -l)
if [[ -r /etc/openvpn/openvpn-status.log ]]; then
vpn_count=$(grep -c "10.8.0" /etc/openvpn/openvpn-status.log 2>/dev/null || echo 0)
fi
if [[ -e /etc/default/dropbear ]]; then
local drp=$(pgrep -f "dropbear" 2>/dev/null | wc -l)
drp_count=$(( drp > 0 ? drp - 1 : 0 ))
fi
local online=$(( ssh_count + vpn_count + drp_count ))
printf '{"onlines":"%s","limite":"2500"}
' "$online" > "$OUT_DIR/online_app"
printf '%s
' "$online" > "$OUT_DIR/online"
}
while true; do
fun_online
sleep 15
done
EOF
chmod +x /etc/vps-manager/onlineapp.sh

# Servicio systemd
cat > /etc/systemd/system/onlineapp.service << EOF
[Unit]
Description=VPS-Manager Online App (usuarios online)
After=network-online.target apache2.service
Wants=network-online.target

[Service]
Type=simple
ExecStart=/bin/bash /etc/vps-manager/onlineapp.sh
Restart=always
RestartSec=5
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable onlineapp.service >/dev/null 2>&1
systemctl restart onlineapp.service

# Limpiar restos antiguos
sed -i '/onlineapp/d' /etc/autostart 2>/dev/null
screen -S onlineapp -X quit 2>/dev/null

echo -e "${C_GREEN}[✔] ${T[Online App activado con systemd (se reinicia al arrancar el VPS]:-Online App activado con systemd (se reinicia al arrancar el VPS}).${C_RST}"
echo -e "${C_NEON_YELLOW}${T[URL de usuarios online para la App]:-URL de usuarios online para la App}:${C_RST}"
echo -e "${C_CYAN}http://$IP:8888/server/online${C_RST}"
fi
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
;;
2)
if [ "$is_running" -gt 0 ]; then
echo -e "${C_YELLOW}[+] ${T[Reiniciando Online App]:-Reiniciando Online App}...${C_RST}"
systemctl restart onlineapp.service
echo -e "${C_GREEN}[✔] ${T[Servicio reiniciado]:-Servicio reiniciado}.${C_RST}"
else
echo -e "${C_RED}[!] ${T[Online App no está activo]:-Online App no está activo}.${C_RST}"
fi
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
;;
0) return ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
}


menu_puertos() {
clear
PORT_BHTTP=$(cat /etc/vps-manager/bhttp_port 2>/dev/null || echo "8080")
PORT_HCR=$(cat /etc/vps-manager/hcr_port 2>/dev/null || echo "8880")
PORT_SSL=$(cat /etc/vps-manager/ssl_port 2>/dev/null || echo "444")

puertos=(22 80 443 53 1194 2081 2083 $PORT_BHTTP $PORT_HCR $PORT_SSL 8181 7100 7200 7300 25000 5432 8888)
nombres=("SSH (OpenSSH)" "HTTP / SSHWS" "Xray SSL/VLESS" "DNS (SlowDNS)" "OpenVPN TCP" "OpenVPN Web" "Trojan TLS" "BHTTP Custom" "HCR Proxy PRO" "SSL / TLS Proxy" "Web Panel UI" "BadVPN (Game 7100)" "BadVPN (Game 7200)" "BadVPN (Game 7300)" "UDP Custom" "CheckUser API" "Online App")

# --- CheckUser avanzado: se detecta por el proceso que realmente escucha (no depende de archivos) ---
declare -A _vistos
for _p in "${puertos[@]}"; do _vistos[$_p]=1; done
chk_add_puerto() { [ -z "$1" ] && return; [ -n "${_vistos[$1]}" ] && return; _vistos[$1]=1; puertos+=("$1"); nombres+=("$2"); }

# 1) Puertos de procesos check.py / 4gcheck.py en escucha
while read -r _lport _pid; do
    _cmd=$(tr '\0' ' ' < "/proc/$_pid/cmdline" 2>/dev/null)
    case "$_cmd" in
        *4gcheck.py*) chk_add_puerto "$_lport" "CheckUser Conecta4G" ;;
        *check.py*)   chk_add_puerto "$_lport" "CheckUser ${TP[Estándar]:-Estándar}" ;;
    esac
done < <(ss -lntp 2>/dev/null | sed -nE 's/^[^ ]+ +[^ ]+ +[^ ]+ +[^ ]*:([0-9]+) +[^ ]+ +.*pid=([0-9]+).*/\1 \2/p')

# 2) Respaldo: puertos guardados (se muestran como INACTIVO si el servicio está detenido)
[ -f /etc/vps-manager/checkuser_port ]   && chk_add_puerto "$(cat /etc/vps-manager/checkuser_port)"   "CheckUser ${TP[Estándar]:-Estándar}"
[ -f /etc/vps-manager/checkuser4g_port ] && chk_add_puerto "$(cat /etc/vps-manager/checkuser4g_port)" "CheckUser Conecta4G"
if [ -f /etc/autostart ]; then
    chk_add_puerto "$(grep -oE "check\.py [0-9]+" /etc/autostart 2>/dev/null | awk '{print $2}' | head -1)"   "CheckUser ${TP[Estándar]:-Estándar}"
    chk_add_puerto "$(grep -oE "4gcheck\.py [0-9]+" /etc/autostart 2>/dev/null | awk '{print $2}' | head -1)" "CheckUser Conecta4G"
fi

$(declare -F vmt_draw_legacy >/dev/null && printf 'vmt_draw_legacy --prompt' || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          🔍 ${T[ESTADO DE PUERTOS Y SERVICIOS]:-ESTADO DE PUERTOS Y SERVICIOS}     ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
    echo ""
    for i in "${!puertos[@]}"; do
    p=${puertos[$i]}; n=${nombres[$i]}
    if ss -lntp 2>/dev/null | grep -q ":$p " || ss -lnup 2>/dev/null | grep -q ":$p " || netstat -tuln 2>/dev/null | grep -q ":$p "; then
    echo -e "  🔹 [${C_NEON_GREEN}${T[ACTIVO]:-ACTIVO}   ${C_RST}] ${T[Puerto]:-Puerto} ${C_NEON_YELLOW}$p${C_RST} ➔ $n"
    else
    echo -e "  🔸 [${C_RED}${T[INACTIVO]:-INACTIVO} ${C_RST}] ${T[Puerto]:-Puerto} ${C_NEON_YELLOW}$p${C_RST} ➔ $n"
    fi
    done

    echo -e "${C_NEON_BLUE}────────────────────────────────────────────────${C_RST}"

    if ss -lnup 2>/dev/null | grep -q ":5667 " || systemctl is-active --quiet zivpn.service; then
    echo -e "  🔹 [${C_NEON_GREEN}${T[ACTIVO]:-ACTIVO}   ${C_RST}] ${T[Puerto]:-Puerto} ${C_NEON_YELLOW}6000-19999${C_RST} ➔ Zivpn UDP"
    else
    echo -e "  🔸 [${C_RED}${T[INACTIVO]:-INACTIVO} ${C_RST}] ${T[Puerto]:-Puerto} ${C_NEON_YELLOW}6000-19999${C_RST} ➔ Zivpn UDP"
    fi
    if systemctl is-active --quiet hysteria.service || ss -lnup 2>/dev/null | grep -q "hysteria"; then
    echo -e "  🔹 [${C_NEON_GREEN}${T[ACTIVO]:-ACTIVO}   ${C_RST}] Hysteria v1   ➔ Hysteria QUIC"
    else
    echo -e "  🔸 [${C_RED}${T[INACTIVO]:-INACTIVO} ${C_RST}] Hysteria v1   ➔ Hysteria QUIC"
    fi

    echo -e "${C_NEON_BLUE}────────────────────────────────────────────────${C_RST}"
)
read -p "${T[Presione Enter para regresar]:-Presione Enter para regresar}..."
}

menu_bot() { bash "${VMT_PROGRAMS[xray/botvpsmanager.sh]}" "${VMT_PROGRAMS[xray/botvpsmanager.py]}" \
    "${VMT_PROGRAMS[xray/provision]}" "${VMT_PROGRAMS[xray/xray_accounts.py]}" "${VMT_PROGRAMS[menu_theme.sh]}"; }
menu_dominio() { clear; echo -e "${C_YELLOW}[+] ${T[Iniciando Gestor SSL]:-Iniciando Gestor SSL}...${C_RST}"; vmt_run_program domain.sh; }
menu_update() {
    clear; echo -e "${C_YELLOW}[+] ${T[Actualizando Panel]:-Actualizando Panel}...${C_RST}"
    # Busca o atualizador novo da main (sem cache): o update.sh local pode
    # estar defasado e era isso que fazia a opcao 6 nao atualizar.
    local tmp base="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main"
    tmp=$(mktemp) || { bash /etc/vps-manager/core/update.sh; return; }
    if { wget -q --timeout=20 --tries=2 --header='Accept: application/vnd.github.raw' -O "$tmp" "https://api.github.com/repos/PhoenixxZ2023/VPS-MANAGER/contents/core/update.sh?ref=main" || wget -q --timeout=20 --tries=2 -O "$tmp" "$base/core/update.sh?t=$(date +%s)"; } && bash -n "$tmp"; then
        install -m 0755 "$tmp" /etc/vps-manager/core/update.sh 2>/dev/null || true
        bash "$tmp"
    else
        bash /etc/vps-manager/core/update.sh
    fi
    rm -f "$tmp"
}
menu_firewall() { vps_firewall_menu; }
menu_swap() { clear; echo -e "${C_YELLOW}[+] ${T[Descargando Gestor de Memoria Virtual]:-Descargando Gestor de Memoria Virtual}...${C_RST}"; vmt_run_program swapmemory.sh; }
menu_autostart() { clear; grep -qxE '[[:space:]]*menussh[[:space:]]*' /root/.bashrc && echo -e "${C_GREEN}[✔] Ya activo.${C_RST}" || (echo -e "
menussh" >> /root/.bashrc; echo -e "${C_GREEN}[✔] ${T[Activado]:-Activado}.${C_RST}"); read -p "Enter..." ;}
menu_banner() { clear; echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗
 ${C_NEON_GREEN}          GESTOR DE BANNER BASE HTML           ${C_NEON_BLUE} 
╚══════════════════════════════════════════════╝${C_RST}
${C_NEON_YELLOW}1.${C_RST} Banner por Defecto
${C_NEON_YELLOW}2.${C_RST} Personalizado HTML
"; read -p "${T[Opción]:-Opción}: " opt_ban; case $opt_ban in 1) TEXTO="<br><font color='cyan'><b>🌟 BIENVENIDO A VPS  MANAGER🌟</b></font><br>" ;; 2) echo -e "${T[Pega HTML]:-Pega HTML}: "; read -r TEXTO ;; *) TEXTO="Bienvenido" ;; esac; echo "$TEXTO" > /etc/issue.net; echo -e "${C_GREEN}[✔] ${T[Banner Global guardado]:-Banner Global guardado}.${C_RST}"; read -p "${T[Presione Enter]:-Presione Enter}..." ; }
menu_info() {
clear
echo -e "${C_CYAN}[+] ${T[Recopilando información del sistema, por favor espere]:-Recopilando información del sistema, por favor espere}...${C_RST}"
DEV="@CloudGT (https://t.me/)"
VER="v5.0 LTS"
CPU_MODEL=$(grep -m1 'model name' /proc/cpuinfo | awk -F: '{print $2}' | sed 's/^[ \t]*//')
CPU_CORES=$(nproc)
CPU_FREQ=$(grep -m1 'cpu MHz' /proc/cpuinfo | awk -F: '{print $2}' | sed 's/^[ \t]*//')
CPU_CACHE=$(grep -m1 'cache size' /proc/cpuinfo | awk -F: '{print $2}' | sed 's/^[ \t]*//')
grep -q -m1 -i 'aes' /proc/cpuinfo && AES="✔ Enabled" || AES="x Disabled"
grep -q -m1 -i -E '(vmx|svm)' /proc/cpuinfo && VIRT_HW="✔ Enabled" || VIRT_HW="x Disabled"
DISK_T=$(df -h / | awk 'NR==2 {print $2}')
DISK_U=$(df -h / | awk 'NR==2 {print $3}')
RAM_T=$(free -m | awk 'NR==2 {print $2}')
RAM_U=$(free -m | awk 'NR==2 {print $3}')
SWAP_T=$(free -m | awk 'NR==3 {print $2}')
SWAP_U=$(free -m | awk 'NR==3 {print $3}')
[ -z "$SWAP_T" ] && SWAP_T="0" && SWAP_U="0"
UPTIME=$(uptime -p | sed 's/up //')
LOAD=$(cat /proc/loadavg | awk '{print $1", "$2", "$3}')
OS=$(cat /etc/os-release | grep -w PRETTY_NAME | cut -d= -f2 | tr -d '"')
ARCH=$(uname -m)
[ "$ARCH" = "x86_64" ] && ARCH="$ARCH (64 Bit)"
KERNEL=$(uname -r)
TCP_C=$(sysctl net.ipv4.tcp_congestion_control 2>/dev/null | awk '{print $3}')
[ -z "$TCP_C" ] && TCP_C="cubic"
VIRT=$(systemd-detect-virt 2>/dev/null || echo "${T[Desconocido]:-Desconocido}")
curl -s4 -m 3 ipinfo.io/ip >/dev/null && IPV4="✔ Online" || IPV4="x Offline"
curl -s6 -m 3 ipinfo.io/ip >/dev/null && IPV6="✔ Online" || IPV6="x Offline"
ORG=$(curl -s -m 3 ipinfo.io/org || echo "${T[Desconocido]:-Desconocido}")
CITY=$(curl -s -m 3 ipinfo.io/city || echo "${T[Desconocido]:-Desconocido}")
COUNTRY=$(curl -s -m 3 ipinfo.io/country || echo "${T[Desconocido]:-Desconocido}")
REGION=$(curl -s -m 3 ipinfo.io/region || echo "${T[Desconocido]:-Desconocido}")
clear
C_T='\033[38;5;111m'
C_V='\033[38;5;114m'
C_L='\033[38;5;239m'
print_line() {
printf "${C_T}%-22s${C_RST} : ${C_V}%s${C_RST}
" "$1" "$2"
}
print_line "${TP[Developer]:-Developer}" "$DEV"
print_line "${TP[Version]:-Version}" "$VER"
echo -e "${C_NEON_BLUE}---------------------------------------------------------${C_RST}"
print_line "${TP[CPU Model]:-CPU Model}" "$CPU_MODEL"
print_line "${TP[CPU Cores]:-CPU Cores}" "$CPU_CORES @ $CPU_FREQ MHz"
print_line "${TP[CPU Cache]:-CPU Cache}" "$CPU_CACHE"
print_line "AES-NI" "$AES"
print_line "VM-x/AMD-V" "$VIRT_HW"
print_line "${TP[Total Disk]:-Total Disk}" "$DISK_T ($DISK_U ${TP[Used]:-Used})"
print_line "${TP[Total RAM]:-Total RAM}" "${RAM_T} MB (${RAM_U} MB ${TP[Used]:-Used})"
print_line "${TP[Total Swap]:-Total Swap}" "${SWAP_T} MB (${SWAP_U} MB ${TP[Used]:-Used})"
print_line "${TP[System Uptime]:-System Uptime}" "$UPTIME"
print_line "${TP[Load Average]:-Load Average}" "$LOAD"
print_line "${TP[OS]:-OS}" "$OS"
print_line "${TP[Arch]:-Arch}" "$ARCH"
print_line "Kernel" "$KERNEL"
print_line "${TP[TCP Congestion Ctrl]:-TCP Congestion Ctrl}" "$TCP_C"
print_line "${TP[Virtualization]:-Virtualization}" "${VIRT^^}"
print_line "IPv4/IPv6" "$IPV4 / $IPV6"
print_line "${TP[Organization]:-Organization}" "$ORG"
print_line "${TP[Location]:-Location}" "$CITY / $COUNTRY"
print_line "${TP[Region]:-Region}" "$REGION"
echo -e "${C_NEON_BLUE}---------------------------------------------------------${C_RST}"
echo -e "${C_T}${T[Calculando I/O Speed]:-Calculando I/O Speed}...${C_RST}"
IO_RES=$(dd if=/dev/zero of=test_$$ bs=64k count=16k conv=fdatasync 2>&1 | awk -F, '{print $3}' | tr -d ' ')
rm -f test_$$
echo -e "\033[1A\033[K\c"
print_line "${TP[I/O Speed (average)]:-I/O Speed (average)}" "$IO_RES"
echo -e "${C_NEON_BLUE}---------------------------------------------------------${C_RST}"
echo -e ""
read -p "${T[Press any key to back]:-Press any key to back}..."
}
uninstall_script() { clear; read -p "⚠️ ${T[¿Desinstalar todo? (s/n]:-¿Desinstalar todo? (s/n}): " conf; if [[ "$conf" == "s" || "$conf" == "S" ]]; then rm -rf /etc/vps-manager; rm -f /usr/local/bin/menussh; [[ ! -f /root/.bashrc ]] || sed -i -E '/^[[:space:]]*menussh[[:space:]]*$/d' /root/.bashrc; echo -e "${C_GREEN}${T[Eliminado]:-Eliminado}.${C_RST}"; exit 0; fi; }
draw_bar() {
local perc=$1; local filled=$((perc / 10)); local empty=$((10 - filled)); local bar=""
for ((i=0; i<filled; i++)); do bar="${bar}█"; done
for ((i=0; i<empty; i++)); do bar="${bar}░"; done
echo -e "[$bar] ${perc}%"
}
# Helper visual para servicios (acepta uno o varios nombres de servicio)
chk_svc() {
    local s
    for s in "$@"; do
        if systemctl is-active --quiet "$s" 2>/dev/null; then
            echo -e "${C_NEON_YELLOW}ON ${C_RST}"
            return
        fi
    done
    echo -e "${C_RED}OFF${C_RST}"
}
while true; do
clear
load_lang
if [ "$SYS_LANG" == "en" ]; then
M_TITLE="             🔥 VPS MANAGER - V2.1  🔥"
M_OS="💻 OS        "
M_IP="🌐 IP        "
M_DOM="🎯 Domain    "
M_CPU="🧠 CPU Usage "
M_RAM="⚡ RAM Usage "
M_CON="👥 Connected "
M_ACT="active users"
M_USR="👥 Users     "
M_CREATED="Created"
M_ONLINE="Online"
M_CAT1="[ ACCOUNT MANAGEMENT ]"
M_OPT1="👤 User Management (SSH)"
M_CAT2="[ TOOLS & SYSTEM ]"
M_OPT2="🛠️ Installers & Protocols Manager"
M_OPT3="🎨 Configure HTML Banner"
M_OPT4="🔍 Ports Monitor (Active / Inactive)"
M_OPT5="🌐 Web Panel Management (Dashboard UI)"
M_OPT6="🔄 Update Script"
M_OPT7="👥 Install CheckUser (Multi-App)"
M_OPT8="🔧 Tools & System (Advanced)"
M_OPT99="❌ Uninstall Script"
M_OPT0="🚪 Exit"
M_SEL="Select an option: "
M_ERR="Invalid option."
elif [ "$SYS_LANG" == "pt" ]; then
M_TITLE="            🔥 VPS MANAGER - V2.1 🔥"
M_OS="💻 ${PT_B}SO${PT_N}       "
M_IP="🌐 IP       "
M_DOM="🎯 ${PT_B}DOMÍNIO${PT_N}  "
M_CPU="🧠 ${PT_B}USO CPU${PT_N}  "
M_RAM="⚡ ${PT_B}USO RAM${PT_N}  "
M_CON="👥 ${PT_B}CONECTADOS${PT_N}"
M_ACT="${PT_B}USUÁRIOS ONLINE${PT_N}"
M_USR="👥 ${PT_B}USUÁRIOS${PT_N} "
M_CREATED="${PT_B}CRIADOS${PT_N}"
M_ONLINE="${PT_B}ONLINE${PT_N}"
M_CAT1="[ ${PT_B}GESTÃO DE CONTAS${PT_N} ]"
M_OPT1="👤 ${PT_B}GESTÃO DE USUÁRIOS (SSH)${PT_N}"
M_CAT2="[ ${PT_B}FERRAMENTAS E SISTEMA${PT_N} ]"
M_OPT2="🛠️ ${PT_B}GERENCIADOR DE INSTALAÇÕES E PROTOCOLOS${PT_N}"
M_OPT3="🎨 ${PT_B}CONFIGURAR BANNER HTML${PT_N}"
M_OPT4="🔍 ${PT_B}MONITOR DE PORTAS (ATIVAS / INATIVAS)${PT_N}"
M_OPT5="🌐 ${PT_B}GERENCIAR PAINEL WEB (DASHBOARD UI)${PT_N}"
M_OPT6="🔄 ${PT_B}ATUALIZAR SCRIPT${PT_N}"
M_OPT7="👥 ${PT_B}INSTALAR CHECKUSER (MULTI-APP)${PT_N}"
M_OPT8="🔧 ${PT_B}FERRAMENTAS E SISTEMA (AVANÇADO)${PT_N}"
M_OPT99="❌ ${PT_B}DESINSTALAR SCRIPT${PT_N}"
M_OPT0="🚪 ${PT_B}SAIR${PT_N}"
M_SEL="${PT_B}SELECIONE UMA OPÇÃO: ${PT_N}"
M_ERR="${PT_B}OPÇÃO INVÁLIDA.${PT_N}"
else
M_TITLE="            🔥 VPS MANAGER - V2.1 🔥"
M_OS="💻 SO       "
M_IP="🌐 IP       "
M_DOM="🎯 Dominio  "
M_CPU="🧠 CPU Uso  "
M_RAM="⚡ RAM Uso  "
M_CON="👥 Conectados"
M_ACT="usuarios Online"
M_USR="👥 Usuarios "
M_CREATED="Creados"
M_ONLINE="En Línea"
M_CAT1="[ GESTIÓN DE CUENTAS ]"
M_OPT1="👤 Gestión de Usuarios (SSH)"
M_CAT2="[ HERRAMIENTAS Y SISTEMA ]"
M_OPT2="🛠️ Gestor de Instalaciones y Protocolos"
M_OPT3="🎨 Configurar Banner HTML"
M_OPT4="🔍 Monitor de Puertos (Activos / Inactivos)"
M_OPT5="🌐 Gestionar Panel Web (Dashboard UI)"
M_OPT6="🔄 Actualizar Script"
M_OPT7="👥 Instalar CheckUser (Multi-App)"
M_OPT8="🔧 Herramientas y Sistema (Avanzado)"
M_OPT99="❌ Desinstalar Script"
M_OPT0="🚪 Salir"
M_SEL="Seleccione una opción: "
M_ERR="Opción inválida."
fi
OS=$(cat /etc/os-release | grep -w PRETTY_NAME | head -n 1 | cut -d "=" -f 2 | sed 's/"//g')
IP=$(curl -s --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}')
read -r RAM_TOTAL RAM_USED < <(LC_ALL=C free -m | awk 'NR==2 {print $2, $3}')
RAM_PER=0
if [[ $RAM_TOTAL =~ ^[1-9][0-9]*$ && $RAM_USED =~ ^[0-9]+$ ]]; then RAM_PER=$(( RAM_USED * 100 / RAM_TOTAL )); fi
CPU_PER=$(LC_ALL=C top -bn1 | awk '/Cpu[(]s[)]/ {for(i=1;i<NF;i++) if($(i+1) ~ /^id[,]*$/) {printf "%d",100-$i; exit}}')
CPU_PER=${CPU_PER:-0}
DISK_PER=$(LC_ALL=C df -P / | awk 'NR==2 {print $5}')
DISK_PER=${DISK_PER:-?}
if SSH_ONLINE_ROWS=$(vps_ssh_online_rows); then
    CONECTADOS=$(awk 'NF {n++} END {print n+0}' <<< "$SSH_ONLINE_ROWS")
else
    SSH_ONLINE_ROWS=''
    CONECTADOS='?'
fi
USERS_CREADOS=$(awk -F: '$3 >= 1000 && $1 != "nobody" {c++} END {print c+0}' /etc/passwd)
SUBDOMINIO=$( [ -f /etc/vps-manager/dominio ] && cat /etc/vps-manager/dominio || echo "${T[No Configurado]:-No Configurado}" )
vmt_main_view
vmt_prompt main
IFS= read -r opcion || exit 0
vmt_after_box_input
vmt_normalize_choice opcion
case $opcion in
1) menu_ssh ;;
2) menu_instaladores ;;
3) menu_banner ;;
4) menu_puertos ;;
5) menu_webpanel_gestion ;;
6) menu_update ;;
7) menu_checkuser ;;
8) menu_herramientas ;;
9) vmt_theme_menu || : ;;
10) vps_lumex_checkuser_menu ;;
11) menu_bot ;;
99) uninstall_script ;;
0) clear; exit 0 ;;
*) echo -e "
${C_RED}[!] ${M_ERR}${C_RST}"; sleep 1 ;;
esac
done
