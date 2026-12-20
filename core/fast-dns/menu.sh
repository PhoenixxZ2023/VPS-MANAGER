#!/usr/bin/env bash
# Adaptador da opção 22: abre o setup e o menu sdns originais.
(( EUID == 0 )) || { printf 'Abra como administrador.\n' >&2; exit 1; }
[[ $# == 1 && -r $1 ]] || { printf 'Setup FAST DNS indisponível.\n' >&2; exit 1; }
setup=$1
menu=/usr/local/bin/sdns

menu_original() {
    [[ -f "$menu" && ! -L "$menu" && -f /root/slowdns/slowdns.env ]] &&
        grep -Fxq 'D=/root/slowdns' "$menu" &&
        grep -Fq 'bash "$D/install.sh" uninstall' "$menu"
}

while :; do
    printf '\nFAST DNS\n[01] INSTALAR / ATUALIZAR FAST DNS\n[02] ABRIR MENU ORIGINAL\n[00] VOLTAR\n'
    read -r -p 'OPÇÃO: ' op || exit 0
    case "$op" in
        1|01)
            if systemctl is-active --quiet vps-slowdns.service ||
               systemctl is-active --quiet vps-manager-fast-dns.service ||
               systemctl is-enabled --quiet vps-manager-fast-dns.service; then
                printf 'Já existe um SlowDNS do VPS-MANAGER ativo ou habilitado. Nenhum serviço foi alterado.\n' >&2
                continue
            fi
            if [[ -e "$menu" || -L "$menu" ]] && ! menu_original; then
                printf 'Já existe outro comando sdns. Nada foi sobrescrito.\n' >&2
                continue
            fi
            if bash "$setup" && menu_original; then bash "$menu"; fi
            ;;
        2|02)
            if menu_original; then bash "$menu"; else printf 'Instale o FAST DNS primeiro.\n'; fi
            ;;
        0|00) exit 0 ;;
        *) printf 'Opção inválida.\n' ;;
    esac
done
