#!/usr/bin/env bash
btun_stack_pick() {
    local value
    printf '%s\n' '' '1. BHTTP PARA SSH' '2. SSH_XHTTP (TLS)' '3. DTPROTO TCP (LOCAL, PORTA 17300)' \
        '4. DTPROTO BHTTP (LOCAL)' '5. DTPROTO XHTTP (TLS)' '0. CANCELAR' >&2
    IFS= read -r -p 'PERFIL: ' value || return 1
    btun_stack_type "$value"
}

btun_stack_menu() (
    local choice type port sshport cert key source fallback
    fallback=/root/BTUN-1.0.44-servidor-source.zip
    while true; do
        printf '\n%s\n' 'VPS-MANAGER  /  BTUN COMPLETO 1.0.44' '1. INSTALAR BINÁRIOS DO ZIP' \
            '2. CONFIGURAR PERFIL / ALTERAR PORTA' '3. INICIAR PERFIL' '4. PARAR PERFIL' \
            '5. VER STATUS' '6. VER LOGS' '8. DESINSTALAR BTUN COMPLETO' '0. VOLTAR PARA PROTOCOLOS'
        IFS= read -r -p 'ESCOLHA UMA OPÇÃO: ' choice || return 0
        case "$choice" in
            1) IFS= read -r -p "ZIP LOCAL DO SERVIDOR [$fallback]: " source || return 0
               btun_stack_prepare "${source:-$fallback}" || : ;;
            2) type=$(btun_stack_pick) || continue
               port=$(btun_stack_default_port "$type") || continue
               if [[ $type != core ]]; then
                   IFS= read -r -p "PORTA TCP [$port]: " choice || return 0
                   port=${choice:-$port}
               fi
               sshport=22; cert=; key=
               if [[ $type == ssh-* ]]; then
                   IFS= read -r -p 'PORTA DO SSH LOCAL [22]: ' sshport || return 0
                   sshport=${sshport:-22}
               fi
               if [[ $type == *-xhttp ]]; then
                   IFS= read -r -p 'CERTIFICADO TLS (fullchain.pem): ' cert || return 0
                   IFS= read -r -p 'CHAVE TLS (privkey.pem): ' key || return 0
               fi
               btun_stack_configure "$type" "$port" "$sshport" "$cert" "$key" || : ;;
            3|4|5|6) type=$(btun_stack_pick) || continue
                case "$choice" in 3) choice=start;; 4) choice=stop;; 5) choice=status;; 6) choice=logs;; esac
                btun_stack_manage "$choice" "$type" || : ;;
            8) btun_stack_remove || : ;;
            0) return 0 ;;
            *) echo 'OPÇÃO INVÁLIDA.' ;;
        esac
        IFS= read -r -p 'ENTER PARA VOLTAR...' choice || return 0
    done
)
