# Apresentação dos submenus BHTTP do VPS-MANAGER.
bhttp_tela() {
    [[ ! -t 1 ]] || printf '\033[2J\033[H'
    printf '\033[1;36m╔══════════════════════════════════════════════╗\n'
    printf '  \033[1;32m🚀 %s\033[0m\n' "$1"
    printf '\033[1;36m╚══════════════════════════════════════════════╝\033[0m\n'
}

bhttp_opcao() {
    local cor=93
    [[ $1 != 0 ]] || cor=91
    printf '  \033[1;%sm%s.\033[0m \033[1m%s\033[0m\n' "$cor" "$1" "$2"
}

bhttp_acoes() {
    local estado
    estado=$(systemctl is-active "$1" 2>/dev/null)
    case "$estado" in
        active) estado=ATIVO ;;
        inactive) estado=INATIVO ;;
        failed) estado=FALHA ;;
        activating) estado=INICIANDO ;;
        deactivating) estado=PARANDO ;;
        *) estado=${estado^^}; estado=${estado:-INDISPONÍVEL} ;;
    esac
    printf '\033[1m  ESTADO: %s\033[0m\n' "$estado"
}

bhttp_pausa() {
    printf '\n\033[1mPRESSIONE ENTER PARA CONTINUAR...\033[0m'
    read -r || exit 0
}
