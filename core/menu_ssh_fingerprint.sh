#!/usr/bin/env bash
# Mostra apenas fingerprints de chaves públicas oferecidas pelo SSH local.
vps_ssh_fingerprint() {
    local host=$1 port=$2 modo=${3:-principal} chaves= impressao=
    if ! [[ $host =~ ^[A-Za-z0-9._:-]+$ && $port =~ ^[0-9]+$ ]]; then
        printf '  O DESTINO SSH NÃO PÔDE SER VALIDADO.\n'
        return 1
    fi
    printf '\n  SSH DE DESTINO: %s:%s\n' "$host" "$port"
    case $host in
        127.0.0.1|localhost|::1) ;;
        *) printf '  DESTINO NÃO LOCAL. CONFIRME O SHA256 NO CONSOLE DO SERVIDOR SSH.\n'; return 1 ;;
    esac
    if ! [[ $port =~ ^[1-9][0-9]{0,4}$ ]] || (( port > 65535 )); then
        printf '  A PORTA DO SSH NÃO FOI IDENTIFICADA.\n'
        return 1
    fi
    if ! command -v ssh-keyscan >/dev/null || ! command -v ssh-keygen >/dev/null; then
        printf '  SSH-KEYSCAN E SSH-KEYGEN NÃO ESTÃO DISPONÍVEIS.\n'
        return 1
    fi
    chaves=$(ssh-keyscan -T 3 -p "$port" -t ed25519,ecdsa,rsa -- "$host" 2>/dev/null) || :
    if [[ -n $chaves ]]; then
        impressao=$(printf '%s\n' "$chaves" | ssh-keygen -E sha256 -lf - 2>/dev/null) || :
    fi
    if [[ -z $impressao ]]; then
        printf '  NENHUMA CHAVE SSH RECEBIDA. CONFIRA SE O SSH LOCAL ESTÁ ATIVO.\n'
        return 1
    fi
    # Prioridade de compatibilidade para o LumeX, não uma alteração na negociação SSH.
    # O Android pode escolher outra chave. Mostra as alternativas só sob demanda.
    awk -v modo="$modo" '
        BEGIN { rank["(ECDSA)"]=1; rank["(ED25519)"]=2; rank["(RSA)"]=3 }
        $2 ~ /^SHA256:[A-Za-z0-9+\/]+$/ && ($NF in rank) && !seen[$2]++ {
            n++
            algo[n]=$NF
            chave[n]=$2
            if (!best || rank[$NF] < rank[algo[best]]) best=n
        }
        END {
            if (!best) { print "  NENHUM FINGERPRINT SSH RECONHECIDO."; exit 1 }
            if (modo == "outras") {
                if (n == 1) { print "  ESTE SSH NÃO OFERECE OUTRAS CHAVES."; exit }
                for (i=1; i<=n; i++) if (i != best) printf "  %s  %s\n", algo[i], chave[i]
            } else {
                print "  COPIE O SHA256 RECOMENDADO PARA O PERFIL NO LUMEX:"
                printf "  %s  %s\n", algo[best], chave[best]
                if (n > 1) print "  SE HOUVER ERRO DE IDENTIDADE, CONSULTE VER OUTRAS CHAVES."
            }
        }
    ' <<<"$impressao"
}

vps_ssh_service_fingerprint() {
    local unit=$1 label=$2 modo=${3:-principal} pid= host= port= target= i
    local -a argv=()
    systemctl is-active --quiet "$unit" 2>/dev/null || return 1
    printf '\n  %s\n' "$label"
    pid=$(systemctl show --property=MainPID --value "$unit" 2>/dev/null) || pid=
    if [[ $pid =~ ^[1-9][0-9]*$ && -r /proc/$pid/cmdline ]]; then
        mapfile -d '' -t argv <"/proc/$pid/cmdline" || :
    fi
    # O processo ativo já recebeu os argumentos expandidos pelo systemd.
    # Nunca executa a configuração nem os argumentos como código.
    case $unit in
        hcr.service|hcr-server.service)
            for ((i=1; i<${#argv[@]}; i++)); do
                case ${argv[i]} in
                    --target) target=${argv[i+1]:-} ;;
                    --target=*) target=${argv[i]#*=} ;;
                esac
            done
            if [[ $target == *:* ]]; then
                port=${target##*:}; host=${target%:*}
                host=${host#\[}; host=${host%\]}
            fi
            ;;
        bhttp-dtunnel.service)
            for ((i=1; i<${#argv[@]}; i++)); do
                case ${argv[i]} in
                    --ssh-port) port=${argv[i+1]:-}; host=127.0.0.1 ;;
                    --ssh-port=*) port=${argv[i]#*=}; host=127.0.0.1 ;;
                esac
            done
            ;;
        superflash-bhttp.service|superflash-bhttp-port-*.service|turboproxy.service)
            for ((i=1; i<${#argv[@]}; i++)); do
                case ${argv[i]} in
                    -backend-host|--backend-host) host=${argv[i+1]:-} ;;
                    -backend-host=*|--backend-host=*) host=${argv[i]#*=} ;;
                    -backend-port|--backend-port) port=${argv[i+1]:-} ;;
                    -backend-port=*|--backend-port=*) port=${argv[i]#*=} ;;
                esac
            done
            ;;
        bhttp.service)
            for ((i=1; i<${#argv[@]}; i++)); do
                [[ ${argv[i]} == /etc/vps-manager/bhttp/BHTTP.py ]] || continue
                target=$(sed -nE 's/^[[:space:]]*"target":[[:space:]]*\{"host":[[:space:]]*"([^"]+)",[[:space:]]*"port":[[:space:]]*([0-9]+)\}.*/\1:\2/p' /etc/vps-manager/bhttp/BHTTP.py 2>/dev/null) || :
                if [[ -n $target && $target != *$'\n'* ]]; then port=${target##*:}; host=${target%:*}; fi
            done
            ;;
    esac
    if [[ -z $host || -z $port ]]; then
        printf '  NÃO FOI POSSÍVEL CONFIRMAR O DESTINO SSH DESTE SERVIÇO.\n'
    else
        vps_ssh_fingerprint "$host" "$port" "$modo" || :
    fi
    # Sucesso aqui significa que o serviço está ativo, mesmo sem chave disponível.
    return 0
}

vps_ssh_fingerprint_menu() {
    local grupo=$1 modo=${2:-principal} encontrado=0 unit remainder
    if [[ $modo == outras ]]; then
        printf '\n  OUTRAS CHAVES DO SSH · %s\n' "$grupo"
    else
        printf '\n  FINGERPRINT SHA256 DO SSH · %s\n' "$grupo"
    fi
    if [[ $grupo == HCR ]]; then
        vps_ssh_service_fingerprint hcr.service 'HCR 1.0' "$modo" && encontrado=1
        vps_ssh_service_fingerprint hcr-server.service 'HCR 2.0' "$modo" && encontrado=1
    else
        vps_ssh_service_fingerprint bhttp.service 'BHTTP 1.0' "$modo" && encontrado=1
        vps_ssh_service_fingerprint superflash-bhttp.service 'SUPERFLASH BHTTP' "$modo" && encontrado=1
        vps_ssh_service_fingerprint bhttp-dtunnel.service 'BHTTP DTUNNEL' "$modo" && encontrado=1
        vps_ssh_service_fingerprint turboproxy.service 'TURBOPROXY-VPN' "$modo" && encontrado=1
        while read -r unit remainder; do
            [[ $unit =~ ^superflash-bhttp-port-[0-9]+\.service$ ]] || continue
            vps_ssh_service_fingerprint "$unit" "$unit" "$modo" && encontrado=1
        done < <(systemctl list-units --type=service --state=active --no-legend --plain 'superflash-bhttp-port-*.service' 2>/dev/null)
    fi
    if (( ! encontrado )); then printf '  NENHUM SERVIÇO %s ATIVO.\n' "$grupo"; fi
    if [[ -t 0 ]]; then read -r -p 'ENTER PARA VOLTAR... ' _ || :; fi
}
