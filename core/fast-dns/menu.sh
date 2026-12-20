#!/usr/bin/env bash
# Recebe o instalador verificado pelo cache do VPS-MANAGER.
[[ $# -eq 1 && -r $1 ]] || { printf 'Instalador FAST DNS indisponível.\\n' >&2; exit 1; }
source "$1" || exit 1
sd_menu() {
    local option
    (( EUID == 0 )) || { sd_error "Abra como administrador."; return 1; }
    command -v flock >/dev/null && command -v ss >/dev/null && command -v ip >/dev/null ||
        { sd_error "Dependências ausentes: flock (util-linux) ou ss/ip (iproute2)."; return 1; }
    exec 9>/run/lock/vps-manager-fast-dns.lock && flock -n 9 ||
        { sd_error "Já há outro menu FAST DNS em execução."; return 1; }
    while :; do
        printf '\nFAST DNS\n'
        systemctl is-active --quiet "$sd_service" && printf 'STATUS: ATIVO\n' || printf 'STATUS: PARADO OU NÃO INSTALADO\n'
        printf '\n[01] INSTALAR FAST DNS\n[02] INICIAR\n[03] PARAR\n[04] VER DADOS DO PERFIL\n[05] VER LOGS\n[00] VOLTAR\n'
        read -r -p "OPÇÃO: " option || return 0
        case $option in
            1|01) sd_prepare ;;
            2|02) sd_start ;;
            3|03) systemctl stop "$sd_service" ;;
            4|04) sd_data ;;
            5|05) journalctl -u "$sd_service" -n 30 --no-pager ;;
            0|00) return 0 ;;
            *) printf 'Opção inválida.\n' ;;
        esac
    done
}
sd_menu
