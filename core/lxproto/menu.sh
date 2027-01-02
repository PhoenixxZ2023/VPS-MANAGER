#!/usr/bin/env bash
# Adaptador da opção 27: LXProto (Payload/SSL/BHTTP), servidor de túnel
# próprio, sem token. Baixa da release oficial PhoenixxZ2023/LXProto com
# verificação SHA-256 de cada asset. Não confundir com a integração
# CheckUser "LXPROTO" (backend local 127.0.0.1:18443), que é outra coisa.
(( EUID == 0 )) || { printf 'Abra como administrador.\n' >&2; return 1 2>/dev/null || exit 1; }

LXPROTO_REPO="${LXPROTO_REPO:-PhoenixxZ2023/LXProto}"
LXPROTO_BIN=/usr/local/bin/lxproto-server
LXPROTO_MENU=/usr/local/bin/lxproto
LXPROTO_SLOWDNS=/usr/local/bin/lxproto-slowdns
LXPROTO_CONFIG_DIR=/etc/lxproto
LXPROTO_UNIT=/etc/systemd/system/lxproto.service

lxproto_download() {
    # $1 = URL, $2 = destino
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 -o "$2" "$1"
    else
        wget -q --timeout=60 --tries=2 -O "$2" "$1"
    fi
}

lxproto_installed_version() {
    if [[ -r $LXPROTO_CONFIG_DIR/VERSION ]]; then
        printf 'v%s' "$(cat "$LXPROTO_CONFIG_DIR/VERSION")"
    elif [[ -x $LXPROTO_BIN ]]; then
        printf 'instalado'
    else
        printf 'não instalado'
    fi
}

lxproto_install() (
    umask 022
    local arch version base tmp asset
    case "$(uname -m)" in
        x86_64) arch=linux-amd64 ;;
        aarch64|arm64) arch=linux-arm64 ;;
        *) echo "LXProto requer amd64 ou arm64."; return 1 ;;
    esac
    command -v sha256sum >/dev/null 2>&1 || { echo "Requer sha256sum (coreutils)."; return 1; }
    # Última release oficial; sem release, não instala nada pela metade.
    version=$(lxproto_download "https://api.github.com/repos/$LXPROTO_REPO/releases/latest" /dev/stdout 2>/dev/null \
        | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    [[ $version == v* ]] || { echo "Não foi possível obter a última release do LXProto."; return 1; }
    base="https://github.com/$LXPROTO_REPO/releases/download/$version"
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    echo "Baixando LXProto $version ($arch)..."
    for asset in "lxproto-server-$arch" lxproto-menu.sh slowdns.sh; do
        lxproto_download "$base/$asset" "$tmp/$asset" &&
        lxproto_download "$base/$asset.sha256" "$tmp/$asset.sha256" &&
        (cd "$tmp" && sha256sum --status -c "$asset.sha256") || {
            echo "Falha ao baixar ou validar $asset (SHA-256). Nada foi instalado."
            return 1
        }
    done
    install -m 755 "$tmp/lxproto-server-$arch" "$LXPROTO_BIN" &&
    install -m 755 "$tmp/lxproto-menu.sh" "$LXPROTO_MENU" &&
    install -m 755 "$tmp/slowdns.sh" "$LXPROTO_SLOWDNS" || {
        echo "Falha ao instalar os arquivos do LXProto."
        return 1
    }
    mkdir -p "$LXPROTO_CONFIG_DIR" || return 1
    # Config existente é preservada em atualização.
    if [[ ! -f $LXPROTO_CONFIG_DIR/config.json ]]; then
        lxproto_download "https://raw.githubusercontent.com/$LXPROTO_REPO/$version/config.example.json" \
            "$LXPROTO_CONFIG_DIR/config.json" || {
            echo "Falha ao baixar a configuração padrão."
            return 1
        }
        chmod 600 "$LXPROTO_CONFIG_DIR/config.json"
    fi
    printf '%s\n' "${version#v}" >"$LXPROTO_CONFIG_DIR/VERSION"
    cat >"$LXPROTO_UNIT" <<'UNIT'
[Unit]
Description=LXProto Server
After=network.target
[Service]
Type=simple
ExecStart=/usr/local/bin/lxproto-server --config /etc/lxproto/config.json
Restart=on-failure
RestartSec=3
LimitNOFILE=65535
NoNewPrivileges=true
PrivateTmp=true
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
ProtectSystem=strict
ReadWritePaths=/etc/lxproto
[Install]
WantedBy=multi-user.target
UNIT
    systemctl daemon-reload &&
    systemctl enable lxproto.service >/dev/null 2>&1 &&
    systemctl restart lxproto.service || {
        echo "LXProto $version instalado, mas o serviço não subiu."
        echo "Veja: journalctl -u lxproto.service -n 50 --no-pager"
        return 1
    }
    sleep 1
    if systemctl is-active --quiet lxproto.service; then
        echo "LXProto $version instalado e rodando (payload 80, SSL 443, BHTTP 7080)."
        echo "Se alguma porta já estiver em uso, só aquele modo fica desativado; veja os logs."
    else
        echo "LXProto $version instalado, mas o serviço não está ativo."
        echo "Veja: journalctl -u lxproto.service -n 50 --no-pager"
        return 1
    fi
)

lxproto_remove() {
    local answer
    read -rp "Remover o LXProto? A configuração em $LXPROTO_CONFIG_DIR será mantida. [s/N] " answer || return 1
    [[ $answer == [sS] ]] || { echo "Remoção cancelada."; return 0; }
    systemctl stop lxproto.service 2>/dev/null || :
    systemctl disable lxproto.service >/dev/null 2>&1 || :
    rm -f "$LXPROTO_UNIT" "$LXPROTO_BIN" "$LXPROTO_MENU" "$LXPROTO_SLOWDNS"
    systemctl daemon-reload
    echo "LXProto removido. Configuração mantida em $LXPROTO_CONFIG_DIR (apague manualmente se quiser)."
}

lxproto_pause() {
    if [[ -t 0 && -t 1 ]]; then
        IFS= read -r -p 'Pressione Enter para voltar ao LXProto...' || return 1
    fi
}

lxproto_menu() {
    local VMT_SCREEN=lxproto VMT_FRAME_WIDTH=0 VMT_FRAME_CURSOR=0
    local VMT_THEME VMT_COLS VMT_A VMT_B VMT_D VMT_OK VMT_WARN VMT_RESET VMT_TEXT VMT_LINE
    local op notice=''
    while :; do
        if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
        vmt_init
        vmt_submenu_open
        vmt_submenu_title 'LXPROTO (PAYLOAD/SSL/BHTTP)'
        if systemctl is-active --quiet lxproto.service 2>/dev/null; then
            vmt_submenu_info "STATUS: "$'\e[1;92m'"ATIVO"$'\e[0m'" · $(lxproto_installed_version) · payload 80 · SSL 443 · BHTTP 7080"
        else
            vmt_submenu_info "STATUS: "$'\e[1;91m'"PARADO"$'\e[0m'" · $(lxproto_installed_version)"
        fi
        if (( VMT_FRAME_WIDTH > 0 )); then vmt_box_border ┣ ┫; fi
        vmt_submenu_choice 01 'INSTALAR / ATUALIZAR LXPROTO'
        vmt_submenu_choice 02 'INICIAR'
        vmt_submenu_choice 03 'PARAR'
        vmt_submenu_choice 04 'REINICIAR'
        vmt_submenu_choice 05 'STATUS E LOGS'
        vmt_submenu_choice 06 'ABRIR MENU LXPROTO'
        vmt_submenu_choice 07 'REMOVER LXPROTO'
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
                lxproto_install || :
                lxproto_pause || return 0
                ;;
            2|02)
                if [[ -x $LXPROTO_BIN ]]; then
                    systemctl start lxproto.service && notice='LXProto iniciado.' || notice='Falha ao iniciar. Veja STATUS E LOGS.'
                else
                    notice='Instale o LXProto primeiro.'
                fi
                ;;
            3|03)
                systemctl stop lxproto.service && notice='LXProto parado.' || notice='Falha ao parar.'
                ;;
            4|04)
                if [[ -x $LXPROTO_BIN ]]; then
                    systemctl restart lxproto.service && notice='LXProto reiniciado.' || notice='Falha ao reiniciar. Veja STATUS E LOGS.'
                else
                    notice='Instale o LXProto primeiro.'
                fi
                ;;
            5|05)
                systemctl status lxproto.service --no-pager || :
                journalctl -u lxproto.service -n 30 --no-pager || :
                lxproto_pause || return 0
                ;;
            6|06)
                if [[ -x $LXPROTO_MENU ]]; then
                    "$LXPROTO_MENU" || :
                else
                    notice='Instale o LXProto primeiro.'
                fi
                ;;
            7|07)
                if [[ -x $LXPROTO_BIN || -f $LXPROTO_UNIT ]]; then
                    lxproto_remove || :
                    lxproto_pause || return 0
                else
                    notice='LXProto não está instalado.'
                fi
                ;;
            0|00) return 0 ;;
            *) notice='Opção inválida.' ;;
        esac
    done
}

lxproto_menu
