#!/usr/bin/env bash
# Carregado pelo menussh. Não executa ações ao importar.
btun_bhttp2_menu() (
    local service=btun-bhttp2.service
    local bin=/usr/local/bin/btun-bhttp2
    local unit=/etc/systemd/system/btun-bhttp2.service
    local pacote_padrao=/root/Servidor-BHTTP-v2-BTUN-Linux.zip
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
            read -r -p "Caminho do ZIP [$pacote_padrao]: " pacote || return 1
            pacote=${pacote:-$pacote_padrao}
            if [[ ! -f $pacote || ! -r $pacote ]]; then
                aviso "ZIP não encontrado: $pacote"
                return 1
            fi
            # Confere o ZIP antes de abrir e extrai apenas o membro correto, sem escrever seus caminhos.
            if ! cp -- "$pacote" "$work/servidor.zip" ||
               ! printf '%s  %s\n' "$pacote_sha" "$work/servidor.zip" | sha256sum --status -c - ||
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
        systemctl is-active --quiet "$service" && anterior_ativo=1
        systemctl is-enabled --quiet "$service" && anterior_habilitado=1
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

    painel() {
        local estado='Não instalado' entrada='' destino='' cor porta_txt=— ssh_txt=—
        local ciano='' verde='' amarelo='' vermelho='' negrito='' reset='' cinza=''
        if terminal_interativo && [[ -z ${NO_COLOR:-} ]]; then
            ciano=$'\033[1;36m'; verde=$'\033[1;32m'; amarelo=$'\033[1;33m'
            vermelho=$'\033[1;31m'; negrito=$'\033[1m'; reset=$'\033[0m'; cinza=$'\033[90m'
        fi
        cor=$amarelo
        if instalacao_propria; then
            read -r entrada destino < <(portas_atuais) || :
            if systemctl is-active --quiet "$service"; then
                estado='Em execução'; cor=$verde
            elif systemctl is-failed --quiet "$service"; then
                estado='Falhou'; cor=$vermelho
            else
                estado='Parado'
            fi
        fi
        if [[ -n $entrada ]]; then porta_txt="$entrada/TCP"; fi
        if [[ -n $destino ]]; then ssh_txt="127.0.0.1:$destino"; fi
        # Limpa só a tela visível. Não apaga o histórico do terminal.
        if terminal_interativo; then printf '\033[H\033[2J'; fi
        printf '%s╭────────────────────────────────╮%s\n' "$ciano" "$reset"
        printf '%s│%s  %s%-29s%s %s│%s\n' "$ciano" "$reset" "$cinza" 'VPS-MANAGER / PROTOCOLOS' "$reset" "$ciano" "$reset"
        printf '%s│%s  %s%-29s%s %s│%s\n' "$ciano" "$reset" "$negrito" 'BHTTP v2 NATIVO (BTUN)' "$reset" "$ciano" "$reset"
        printf '%s├────────────────────────────────┤%s\n' "$ciano" "$reset"
        # As etiquetas com acento são fixas para alinhar por colunas no terminal.
        local status_txt
        case $estado in
            'Não instalado') status_txt='Não instalado     ' ;;
            'Em execução') status_txt='Em execução       ' ;;
            *) printf -v status_txt '%-18s' "$estado" ;;
        esac
        printf '%s│%s  Estado     %s%s%s %s│%s\n' "$ciano" "$reset" "$cor" "$status_txt" "$reset" "$ciano" "$reset"
        if [[ $porta_txt == — ]]; then printf '%s│%s  Porta TCP  —                  %s│%s\n' "$ciano" "$reset" "$ciano" "$reset"
        else printf '%s│%s  Porta TCP  %-18s %s│%s\n' "$ciano" "$reset" "$porta_txt" "$ciano" "$reset"; fi
        if [[ $ssh_txt == — ]]; then printf '%s│%s  SSH local  —                  %s│%s\n' "$ciano" "$reset" "$ciano" "$reset"
        else printf '%s│%s  SSH local  %-18s %s│%s\n' "$ciano" "$reset" "$ssh_txt" "$ciano" "$reset"; fi
        printf '%s╰────────────────────────────────╯%s\n' "$ciano" "$reset"

        printf '\n  %sCONFIGURAÇÃO%s\n' "$ciano" "$reset"
        printf '  %s1.%s Instalar / atualizar\n  %s2.%s Alterar portas\n' "$amarelo" "$reset" "$amarelo" "$reset"
        printf '\n  %sSERVIÇO%s\n' "$ciano" "$reset"
        local n=3 label
        for label in 'Ver status' 'Ver últimos logs' 'Iniciar' 'Reiniciar' 'Parar'; do
            printf '  %s%d.%s %s\n' "$amarelo" "$n" "$reset" "$label"
            n=$((n + 1))
        done
        printf '\n  %s8. Desinstalar BTUN%s\n  0. Voltar para Protocolos\n\n' "$vermelho" "$reset"
    }

    if (( EUID != 0 )); then aviso 'Abra o menussh como root.'; return 1; fi
    local opcao
    while true; do
        painel
        read -r -p 'Escolha uma opção: ' opcao || return 0
        case $opcao in
            1) alterar configurar instalar; limpar ;;
            2) alterar configurar portas; limpar ;;
            3) acao status ;;
            4) if instalacao_propria; then journalctl --no-pager -u "$service" -n 40; else aviso 'BTUN não instalado por este menu.'; fi ;;
            5) alterar acao start ;;
            6) alterar acao restart ;;
            7) alterar acao stop ;;
            8) alterar remover ;;
            0) return 0 ;;
            *) aviso 'Opção inválida.' ;;
        esac
        if terminal_interativo; then
            read -r -p 'Enter para voltar ao menu BTUN... ' _ || return 0
        fi
    done
)
