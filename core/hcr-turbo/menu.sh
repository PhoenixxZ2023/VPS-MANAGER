#!/usr/bin/env bash

hcr_turbo_manage() {
    hcr_turbo_managed_port >/dev/null || { echo 'UNIDADE AUSENTE OU MODIFICADA.' >&2; return 1; }
    case "$1" in
        start|stop) systemctl "$1" hcr-turbo.service ;;
        status) systemctl status hcr-turbo.service --no-pager ;;
        logs) journalctl -u hcr-turbo.service -n 30 --no-pager ;;
        *) return 2 ;;
    esac
}

hcr_turbo_lab_menu() {
    local choice zip port current
    while true; do
        printf '\033[1mHCR TURBO 0.1.0 • LABORATÓRIO LOCAL\033[0m\n'
        if current=$(hcr_turbo_managed_port); then printf 'PORTA LOCAL: %s\n' "$current"; fi
        printf '%s\n' '1. INSTALAR AUTOMATICAMENTE' '2. INICIAR' '3. PARAR E LIBERAR PORTA' '4. VER STATUS' '5. VER LOGS' '6. INSTALAR VIA ZIP LOCAL' '7. ALTERAR PORTA LOCAL' '8. DESINSTALAR HCR TURBO' '9. INSTALAR BINÁRIO ORIGINAL DO FORJADO (ZIP LOCAL)' '0. VOLTAR'
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        case "$choice" in
            1) IFS= read -r -p 'PORTA LOCAL [18880]: ' port || return 0
               hcr_turbo_install "" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            2) hcr_turbo_manage start || : ;;
            3) hcr_turbo_manage stop || : ;;
            4) hcr_turbo_manage status || : ;;
            5) hcr_turbo_manage logs || : ;;
            6) IFS= read -r -p 'CAMINHO DO ZIP: ' zip || return 0
               [[ -n $zip ]] || continue
               IFS= read -r -p 'PORTA LOCAL [18880]: ' port || return 0
               hcr_turbo_install "$zip" "${port:-18880}" || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            7) IFS= read -r -p 'NOVA PORTA LOCAL: ' port || return 0
               hcr_turbo_change_port "$port" || : ;;
            8) hcr_turbo_uninstall || : ;;
            9) IFS= read -r -p 'CAMINHO DO ZIP ORIGINAL DO FORJADO: ' zip || return 0
               [[ -n $zip ]] || continue
               IFS= read -r -p 'PORTA LOCAL [18880]: ' port || return 0
               hcr_turbo_install "$zip" "${port:-18880}" forjado || echo 'INSTALAÇÃO NÃO CONCLUÍDA.' ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    source "$(dirname -- "${BASH_SOURCE[0]}")/install.sh" || exit 1
    hcr_turbo_lab_menu
fi
