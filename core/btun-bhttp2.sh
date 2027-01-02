#!/usr/bin/env bash
# Carregado pelo menussh. Não executa ações ao importar.
btun_bhttp2_menu() (
    local service=btun-bhttp2.service
    local bin=/usr/local/bin/btun-bhttp2
    local unit=/etc/systemd/system/btun-bhttp2.service
    local pacote_padrao=/root/Servidor-BHTTP-v2-BTUN-Linux.zip
    local pacote_url='https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/Servidor-BHTTP-v2-BTUN-Linux.zip'
    local pacote_url_fallback='https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/btun/1.0.44/Servidor-BHTTP-v2-BTUN-Linux.zip'
    local pacote_sha=d2761b00bceae4d19b1bc2c408c7dd6a662ed0e5cb9c0d0d55ba59c3160b48c3
    local work=
    trap '[[ -z $work ]] || rm -rf -- "$work"' EXIT

    aviso() { printf '  %s\n' "$*" >&2; }
    porta_valida() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }
    instalacao_propria() {
        [[ -f $unit && ! -L $unit && ! -L $bin ]] && grep -Fxq '# Gerenciado pelo VPS-MANAGER: BTUN BHTTP v2' "$unit"
    }
    escuta() { ss -H -ltnp "sport = :$1"; }
    escuta_propria() {
        local pid
        pid=$(systemctl show --property=MainPID --value "$service") || return 1
        [[ $pid =~ ^[1-9][0-9]*$ ]] && [[ $1 == *"pid=$pid,"* ]]
    }
    limpar() { if [[ -n $work ]]; then rm -rf -- "$work"; work=; fi; }

    portas_atuais() {
        sed -nE 's/^ExecStart=.* -listen 0\.0\.0\.0:([0-9]+) -target 127\.0\.0\.1:([0-9]+)$/\1 \2/p' "$unit"
    }

    configurar() {
        local modo=$1
        local arch digest pacote entrada destino conexoes atual_entrada atual_destino cap=
        local anterior_ativo=0 anterior_habilitado=0 n
        for n in sha256sum ss timeout systemctl; do
            command -v "$n" >/dev/null || { aviso "Comando necessário: $n."; return 1; }
        done
        if [[ -e $unit || -e $bin || -L $unit || -L $bin ]] && ! instalacao_propria; then
            aviso "Já existem arquivos com o nome do BTUN que não pertencem a este instalador."
            return 1
        fi
        if [[ $modo == portas ]]; then
            instalacao_propria || { aviso 'Instale o BTUN pela opção 1 primeiro.'; return 1; }
        else
            command -v unzip >/dev/null || { aviso 'Comando necessário: unzip.'; return 1; }
        fi
        case $(uname -m) in
            x86_64|amd64) arch=amd64; digest=42e44845b94d8f8aa7402641c85284e42741744b21899d78071101b7dccfc3e1 ;;
            aarch64|arm64) arch=arm64; digest=81b1bd1895cbed1324f260e827048cf6a5520cc59db34414e732532ffb3f818d ;;
            *) aviso 'Arquitetura não suportada. Use Linux AMD64 ou ARM64.'; return 1 ;;
        esac
        if instalacao_propria; then
            read -r atual_entrada atual_destino < <(portas_atuais) || :
        fi
        read -r -p "Porta TCP pública do BTUN [${atual_entrada:-7080}]: " entrada || return 1
        read -r -p "Porta do SSH local [${atual_destino:-22}]: " destino || return 1
        entrada=${entrada:-${atual_entrada:-7080}}
        destino=${destino:-${atual_destino:-22}}
        if ! porta_valida "$entrada" || ! porta_valida "$destino" || [[ $entrada == "$destino" ]]; then
            aviso 'Use duas portas diferentes, de 1 a 65535.'
            return 1
        fi
        conexoes=$(escuta "$entrada") || { aviso 'Não foi possível verificar a porta TCP.'; return 1; }
        if [[ -n $conexoes ]] && ! { [[ $entrada == "${atual_entrada:-}" ]] && escuta_propria "$conexoes"; }; then
            aviso "Porta TCP $entrada ocupada. Nenhum serviço foi alterado."
            return 1
        fi
        # Exige um destino SSH de verdade; nunca encaminha para um host externo.
        if ! timeout 4 bash -c 'exec 3<>"/dev/tcp/127.0.0.1/$1" && IFS= read -r banner <&3 && [[ $banner == SSH-* ]]' _ "$destino" 2>/dev/null; then
            aviso "Sem resposta SSH em 127.0.0.1:$destino. Confira a porta local."
            return 1
        fi
        work=$(mktemp -d) || return 1
        if [[ $modo == portas ]]; then
            # Reutiliza somente o binário oficial instalado; não pede outro ZIP.
            if [[ ! -x $bin ]] ||
               ! printf '%s  %s\n' "$digest" "$bin" | sha256sum --status -c -; then
                aviso 'Binário instalado ausente ou inválido. Use a opção 1 para reinstalar.'
                return 1
            fi
        else
            read -r -p 'ZIP local (opcional; Enter baixa automaticamente): ' pacote || return 1
            if [[ -z $pacote && -r $pacote_padrao && -f $pacote_padrao ]] &&
               printf '%s  %s\n' "$pacote_sha" "$pacote_padrao" | sha256sum --status -c -; then
                pacote=$pacote_padrao
            fi
            if [[ -n $pacote ]]; then
                if [[ ! -f $pacote || ! -r $pacote ]] || ! cp -- "$pacote" "$work/servidor.zip"; then
                    aviso "Não foi possível ler o ZIP local: $pacote"
                    return 1
                fi
            else
                command -v curl >/dev/null || { aviso 'Instale o curl ou informe o caminho de um ZIP local.'; return 1; }
                aviso 'Baixando BTUN 1.0.44 do VPS-MANAGER...'
                if ! { curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
                    --connect-timeout 10 --max-time 45 --retry 2 --retry-max-time 90 \
                    --max-filesize 5242880 --output "$work/servidor.zip" "$pacote_url" ||
                    curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
                    --connect-timeout 10 --max-time 45 --retry 2 --retry-max-time 90 \
                    --max-filesize 5242880 --output "$work/servidor.zip" "$pacote_url_fallback"; }; then
                    aviso 'Não foi possível baixar o ZIP. Nenhum serviço foi alterado.'
                    return 1
                fi
            fi
            # Confere o ZIP antes de abrir e extrai apenas o membro da arquitetura.
            if ! printf '%s  %s\n' "$pacote_sha" "$work/servidor.zip" | sha256sum --status -c - ||
               ! unzip -p "$work/servidor.zip" "bilola-server-linux-$arch" >"$work/server" ||
               ! printf '%s  %s\n' "$digest" "$work/server" | sha256sum --status -c -; then
                aviso 'ZIP ou binário não confere com o pacote BTUN esperado. Nada foi instalado.'
                return 1
            fi
        fi
        if (( entrada < 1024 )); then cap=CAP_NET_BIND_SERVICE; fi
        cat >"$work/unit" <<UNIT
# Gerenciado pelo VPS-MANAGER: BTUN BHTTP v2
[Unit]
Description=BTUN BHTTP v2 para SSH local
After=network.target

[Service]
Type=exec
ExecStart=$bin -listen 0.0.0.0:$entrada -target 127.0.0.1:$destino
DynamicUser=yes
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
CapabilityBoundingSet=$cap
AmbientCapabilities=$cap
Restart=on-failure
RestartSec=2s

[Install]
WantedBy=multi-user.target
UNIT
        [[ ! -f $unit ]] || cp -p -- "$unit" "$work/old-unit" || return 1
        [[ $modo == portas || ! -f $bin ]] || cp -p -- "$bin" "$work/old-bin" || return 1
        # Na primeira instalação a unidade ainda não existe no systemd.
        if [[ -f $unit ]]; then
            systemctl is-active --quiet "$service" 2>/dev/null && anterior_ativo=1
            systemctl is-enabled --quiet "$service" 2>/dev/null && anterior_habilitado=1
        fi
        if { [[ $modo == portas ]] || install -m 0755 "$work/server" "$bin"; } &&
           install -m 0644 "$work/unit" "$unit" &&
           systemctl daemon-reload &&
           { { [[ $modo == portas ]] && (( ! anterior_ativo )); } ||
             { systemctl restart "$service" && aguardar_escuta "$entrada"; }; } &&
           { [[ $modo == portas ]] || systemctl enable "$service"; }; then
            if [[ $modo == portas ]] && (( ! anterior_ativo )); then
                aviso "Portas salvas: BTUN $entrada/TCP e SSH local $destino. O serviço continua parado."
            else
                aviso "BTUN ativo na porta TCP $entrada, usando o SSH local na $destino."
            fi
            aviso 'Se houver firewall, permita essa porta TCP apenas das redes autorizadas.'
            if [[ $modo == instalar ]]; then
                vps_ssh_fingerprint 127.0.0.1 "$destino" || :
            fi
            return 0
        fi
        aviso 'Não foi possível aplicar a configuração do BTUN. Restaurando a configuração anterior.'
        systemctl stop "$service" || aviso 'Não foi possível parar o serviço BTUN.'
        if (( ! anterior_habilitado )); then systemctl disable "$service" 2>/dev/null || :; fi
        if [[ -f $work/old-unit ]]; then
            cp -p -- "$work/old-unit" "$unit" || aviso 'Falha restaurando a unidade anterior.'
        else
            rm -f -- "$unit"
        fi
        if [[ $modo != portas ]]; then
            if [[ -f $work/old-bin ]]; then
                cp -p -- "$work/old-bin" "$bin" || aviso 'Falha restaurando o binário anterior.'
            else
                rm -f -- "$bin"
            fi
        fi
        systemctl daemon-reload || aviso 'Não foi possível recarregar o systemd.'
        if (( anterior_ativo )); then systemctl start "$service" || aviso 'A instância anterior não voltou a iniciar.'; fi
        return 1
    }
    aguardar_escuta() {
        local i conexoes
        for ((i=0; i<15; i++)); do
            conexoes=$(escuta "$1") || return 1
            if [[ -n $conexoes ]] && escuta_propria "$conexoes"; then return 0; fi
            sleep .2
        done
        journalctl --no-pager -u "$service" -n 12 >&2 || :
        return 1
    }
    remover() {
        local resposta
        instalacao_propria || { aviso 'BTUN não instalado por este menu.'; return 1; }
        read -r -p 'Desinstalar somente o BTUN BHTTP v2? [s/N]: ' resposta || return 1
        [[ $resposta == [sS] ]] || return 0
        systemctl disable --now "$service" &&
            rm -f -- "$unit" "$bin" &&
            systemctl daemon-reload || { aviso 'Não foi possível concluir a remoção.'; return 1; }
        aviso 'BTUN removido. Os demais serviços não foram alterados.'
    }
    alterar() {
        local lock_fd
        command -v flock >/dev/null || { aviso 'Comando necessário: flock.'; return 1; }
        exec {lock_fd}>/etc/vps-manager/core/.btun-bhttp2.lock || return 1
        if ! flock -n "$lock_fd"; then
            aviso 'Já existe uma alteração do BTUN em andamento.'
        else
            "$@"
        fi
        exec {lock_fd}>&-
    }
    acao() {
        instalacao_propria || { aviso 'BTUN não instalado por este menu.'; return 1; }
        systemctl --no-pager "$1" "$service"
    }

    terminal_interativo() { [[ -t 0 && -t 1 && ${TERM:-dumb} != dumb ]]; }

    ver_sha() {
        local entrada destino modo=${1:-principal}
        if ! instalacao_propria || ! systemctl is-active --quiet "$service" 2>/dev/null; then
            aviso 'INICIE O BTUN PARA VER O SHA256 DO SSH.'
            return 1
        fi
        read -r entrada destino < <(portas_atuais) || { aviso 'PORTA SSH NÃO IDENTIFICADA.'; return 1; }
        vps_ssh_fingerprint 127.0.0.1 "$destino" "$modo"
    }

    painel() {
        local estado='NÃO INSTALADO' entrada='' destino='' porta_txt=— ssh_txt=—
        local ouro='' claro='' contorno='' verde='' vermelho='' reset='' cor=''
        if (( ${menu_tty:-0} )); then
            claro=$'\033[1m'; reset=$'\033[0m'
            if [[ -z ${NO_COLOR:-} ]]; then
                ouro=$'\033[1;93m'; claro=$'\033[1;97m'; contorno=$'\033[1;90m'
                verde=$'\033[1;92m'; vermelho=$'\033[1;91m'
            fi
        fi
        ouro=${ouro:-$claro}
        verde=${verde:-$claro}
        vermelho=${vermelho:-$claro}
        cor=$ouro
        if instalacao_propria; then
            read -r entrada destino < <(portas_atuais) || :
            if systemctl is-active --quiet "$service"; then
                estado='EM EXECUÇÃO'; cor=$verde
            elif systemctl is-failed --quiet "$service"; then
                estado='FALHOU'; cor=$vermelho
            else
                estado='PARADO'
            fi
        fi
        [[ -z $entrada ]] || porta_txt="$entrada/TCP"
        [[ -z $destino ]] || ssh_txt="127.0.0.1:$destino"

        # Preenche pela contagem de caracteres, não pelo tamanho UTF-8 em bytes.
        linha() {
            local rotulo=$1 estilo=$2 prefixo=${3:-} espacos
            printf -v espacos '%*s' "$((30 - ${#rotulo} - ${#prefixo}))" ''
            printf '%s│%s  ' "$contorno" "$reset"
            [[ -z $prefixo ]] || printf '%s%s%s' "$ouro" "$prefixo" "$reset"
            printf '%s%s%s%s%s│%s\n' "$estilo" "$rotulo" "$reset" "$espacos" "$contorno" "$reset"
        }
        divisoria() { printf '%s├────────────────────────────────┤%s\n' "$contorno" "$reset"; }

        printf '%s╭────────────────────────────────╮%s\n' "$contorno" "$reset"
        linha 'VPS-MANAGER  /  PROTOCOLOS' "$claro"
        linha 'BHTTP V2 NATIVO (BTUN)' "$ouro"
        divisoria
        linha "ESTADO: $estado" "$cor"
        linha "PORTA TCP: $porta_txt" "$claro"
        linha "SSH LOCAL: $ssh_txt" "$claro"
        divisoria
        linha 'CONFIGURAÇÃO' "$ouro"
        linha 'INSTALAR / ATUALIZAR' "$claro" '1. '
        linha 'ALTERAR PORTAS' "$claro" '2. '
        divisoria
        linha 'SERVIÇO' "$ouro"
        linha 'VER STATUS' "$claro" '3. '
        linha 'VER ÚLTIMOS LOGS' "$claro" '4. '
        linha 'INICIAR' "$claro" '5. '
        linha 'REINICIAR' "$claro" '6. '
        linha 'PARAR' "$claro" '7. '
        linha 'VER SHA256 DO SSH' "$claro" '9. '
        linha 'VER OUTRAS CHAVES' "$claro" '10. '
        divisoria
        linha 'DESINSTALAR BTUN' "$vermelho" '8. '
        linha 'VOLTAR PARA PROTOCOLOS' "$claro" '0. '
        printf '%s╰────────────────────────────────╯%s\n\n' "$contorno" "$reset"
    }

    ler_menu() {
        local rotulo=$1
        if terminal_interativo; then
            printf '\033[1m%s\033[0m' "$rotulo"
        fi
        IFS= read -r "$2"
    }

    if (( EUID != 0 )); then aviso 'Abra o menussh como root.'; return 1; fi
    local opcao menu_tty=0
    terminal_interativo && menu_tty=1
    while true; do
        (( ! menu_tty )) || printf '\033[H\033[2J'
        $(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
            painel
        )
        ler_menu 'ESCOLHA UMA OPÇÃO: ' opcao || return 0
        if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice opcao; fi
        case $opcao in
            1) alterar configurar instalar; limpar ;;
            2) alterar configurar portas; limpar ;;
            3) acao status ;;
            4) if instalacao_propria; then journalctl --no-pager -u "$service" -n 40; else aviso 'BTUN não instalado por este menu.'; fi ;;
            5) alterar acao start ;;
            6) alterar acao restart ;;
            7) alterar acao stop ;;
            8) alterar remover ;;
            9) ver_sha ;;
            10) ver_sha outras ;;
            0) return 0 ;;
            *) aviso 'Opção inválida.' ;;
        esac
        if terminal_interativo; then
            ler_menu 'ENTER PARA VOLTAR AO MENU BTUN... ' _ || return 0
        fi
    done
)
