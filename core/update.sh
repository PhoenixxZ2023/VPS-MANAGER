#!/bin/bash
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
# Módulo: Actualizador del Panel Principal
# ==========================================
C_RED='\033[1;31m'; C_GREEN='\033[1;32m'; C_YELLOW='\033[1;33m'; C_CYAN='\033[1;36m'; C_NC='\033[0m'

clear
echo -e "${C_CYAN}================================================${C_NC}"
echo -e "${C_GREEN}        ${T[ACTUALIZADOR DE PANEL VPS MANAGER]:-ACTUALIZADOR DE PANEL VPS MANAGER}       ${C_NC}"
echo -e "${C_CYAN}================================================${C_NC}"

echo -e "${C_YELLOW}[+] ${T[Buscando actualizaciones en GitHub]:-Buscando actualizaciones en GitHub}...${C_NC}"
panel_tmp=$(mktemp /usr/local/bin/.menussh.XXXXXX) || exit 1
trap 'rm -f "$panel_tmp"' EXIT
if { wget -q --header='Accept: application/vnd.github.raw' -O "$panel_tmp" "https://api.github.com/repos/PhoenixxZ2023/VPS-MANAGER/contents/update/menu?ref=main" ||
     wget -qO "$panel_tmp" "https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/update/menu?t=$(date +%s)"; } &&
   grep -q '^carregar_modulos()' "$panel_tmp" &&
   bash -n "$panel_tmp" && bash "$panel_tmp" --preparar-modulos &&
   chmod 0755 "$panel_tmp" && mv -f "$panel_tmp" /usr/local/bin/menussh; then
    exec /usr/local/bin/menussh
fi
echo -e "${C_RED}Falha ao atualizar o painel ou seus módulos.${C_NC}" >&2
echo "Pode ser cache do GitHub: espere 2-3 minutos e tente a opcao 6 de novo." >&2
read -rp "Pressione Enter para voltar ao menu..." _ || true
exec /usr/local/bin/menussh
