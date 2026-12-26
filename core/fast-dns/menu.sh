#!/usr/bin/env bash
# Adaptador da opção 22: abre o setup e o menu de gerenciamento sdns.
(( EUID == 0 )) || { printf 'Abra como administrador.\n' >&2; exit 1; }
[[ $# == 1 && -r $1 ]] || { printf 'Setup FAST DNS indisponível.\n' >&2; exit 1; }
setup=$1
menu=/usr/local/bin/sdns

menu_original() {
    [[ -f "$menu" && ! -L "$menu" && -f /root/slowdns/slowdns.env ]] &&
        grep -Fxq 'D=/root/slowdns' "$menu" &&
        grep -Fq 'bash "$D/install.sh" uninstall' "$menu"
}

fast_dns_menu() {
    local VMT_SCREEN=fast_dns VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local VMT_THEME VMT_COLS VMT_A VMT_B VMT_D VMT_OK VMT_WARN VMT_RESET VMT_TEXT VMT_LINE
    local op notice=''
    while :; do
        if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'FAST DNS'
        if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
        vmt_submenu_choice 01 'INSTALAR / ATUALIZAR FAST DNS'
        vmt_submenu_choice 02 'GERENCIAR FAST DNS'
        vmt_submenu_choice 00 'VOLTAR'
        if [[ -n $notice ]]; then
            if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
            vmt_submenu_info "$notice"
        fi
        vmt_prompt
        IFS= read -r op || return 0
        vmt_after_box_input
        notice=''
        case "$op" in
            1|01)
                if systemctl is-active --quiet vps-slowdns.service ||
                   systemctl is-active --quiet vps-manager-fast-dns.service ||
                   systemctl is-enabled --quiet vps-manager-fast-dns.service; then
                    notice='Já existe um SlowDNS do VPS-MANAGER ativo ou habilitado. Nenhum serviço foi alterado.'
                    continue
                fi
                if [[ -e "$menu" || -L "$menu" ]] && ! menu_original; then
                    notice='Já existe outro comando sdns. Nada foi sobrescrito.'
                    continue
                fi
                if bash "$setup" && menu_original; then
                    # O subshell mantém o tema versionado já carregado e
                    # isola o exit e as funções internas do comando sdns.
                    ( source "$menu" )
                elif [[ -t 0 && -t 1 ]]; then
                    IFS= read -r -p 'Pressione Enter para voltar ao FAST DNS...' || return 0
                fi
                ;;
            2|02)
                if ! menu_original; then
                    notice='Instale o FAST DNS primeiro.'
                elif bash "$setup" --atualizar-menu; then
                    # O subshell mantém o tema versionado já carregado e
                    # isola o exit e as funções internas do comando sdns.
                    ( source "$menu" )
                else
                    notice='Não foi possível atualizar o menu sdns.'
                fi
                ;;
            0|00) return 0 ;;
            *) notice='Opção inválida.' ;;
        esac
    done
}

fast_dns_menu
