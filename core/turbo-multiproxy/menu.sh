#!/usr/bin/env bash
cd -- "$(dirname -- "$0")" || exit 1
case "${1:-multi}" in
    multi) name="TURBO MULTIPROXY"; unit=turbo-multiproxy; config=/etc/turbo-multiproxy.conf; installer=./install.sh ;;
    vpn) name="TURBOPROXY-VPN"; unit=turboproxy; config=/etc/turboproxy/portas.conf; installer=../turboproxy/install.sh ;;
    *) exit 1 ;;
esac
if [[ ${1:-multi} == vpn ]]; then
    declare -F bhttp_tela >/dev/null || source ../bhttp_menu_ui.sh || exit 1
fi
while true; do
    if [[ ${1:-multi} == vpn ]]; then
        [[ ! -t 1 ]] || clear
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            bhttp_tela "$name"
            bhttp_acoes "$unit"
            if [[ -r $config ]]; then
                while IFS='=' read -r key value; do
                    case $key in
                        BHTTP_PORT) printf '  \033[1mPORTA PÚBLICA: %s\033[0m\n' "$value" ;;
                        SSH_PORT) printf '  \033[1mPORTA SSH: %s\033[0m\n' "$value" ;;
                    esac
                done < "$config"
            fi
            printf '\n'
            bhttp_opcao 1 INSTALAR
            bhttp_opcao 2 'INICIAR OU REINICIAR'
            bhttp_opcao 3 PARAR
            bhttp_opcao 4 'VER LOGS'
            bhttp_opcao 0 'VOLTAR AO MENU BHTTP'
            printf '\n\033[1mSELECIONE UMA OPÇÃO: \033[0m'
        )
        read -r choice || exit 0
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
        [[ $choice != 0 ]] || exit 0
        bhttp_tela "$name"
    else
    $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
        printf '\n%s | %s\n' "$name" "$(systemctl is-active "$unit" 2>/dev/null)"
        [[ ! -f $config ]] || cat "$config"
        printf '1. Instalar\n2. Iniciar ou reiniciar\n3. Parar\n4. Ver log\n0. Voltar\n'
    )
    read -rp "Opção: " choice || exit 0
    if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice choice; fi
    fi
    case $choice in
        1) bash "$installer" ;;
        2) systemctl restart "$unit" ;;
        3) systemctl stop "$unit" ;;
        4) journalctl -u "$unit" -n 30 --no-pager ;;
        0) exit 0 ;;
        *) echo "Opção inválida." ;;
    esac
    if [[ ${1:-multi} == vpn ]]; then bhttp_pausa; fi
done
