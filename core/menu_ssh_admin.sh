#!/usr/bin/env bash
# Ações da gestão SSH. Uma tela por opção; o menu pai só reaparece ao voltar.

vps_ssh_local_uid() {
    local LC_ALL=C
    [[ $1 =~ ^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}$ ]] || return 1
    awk -F: -v name="$1" '$1==name && $3>=1000 && $3<65534 {print $3; ok=1; exit} END {exit !ok}' /etc/passwd
}

vps_ssh_target() {
    local -n target=$1 target_uid=$2
    local entered uid_found
    while vps_ssh_ask entered 'Usuário (0 para voltar):'; do
        if uid_found=$(vps_ssh_local_uid "$entered"); then
            target=$entered target_uid=$uid_found
            return 0
        fi
        vps_ssh_notice error 'Usuário local não encontrado ou inválido. Digite novamente.'
    done
    return 1
}

vps_ssh_users_report() {
    local name end today sec remaining
    today=$(date +%F)
    today=$(TZ=UTC0 date -d "$today" +%s) || return 1
    echo 'USUÁRIOS SSH E VENCIMENTOS'
    echo '────────────────────'
    while IFS= read -r name; do
        end=$(LC_ALL=C chage -l -- "$name" | awk -F': *' '/^Account expires/ { print $2; exit }')
        if [[ $end == never ]]; then end='Sem vencimento'
        elif [[ -n $end ]] && end=$(LC_ALL=C date -d "$end" +%F 2>/dev/null) &&
            sec=$(TZ=UTC0 date -d "$end" +%s 2>/dev/null); then
            remaining=$(( (sec - today) / 86400 ))
            (( remaining >= 0 )) || remaining=0
            end="$end ($remaining dias restantes)"
        else end='Não confirmado'; fi
        printf '%s  ·  %s\n' "$name" "$end"
    done < <(awk -F: '$3 >= 1000 && $3 < 65534 {print $1}' /etc/passwd)
}

vps_ssh_remove_banner() (
    local name=$1 cfg=/etc/ssh/sshd_config backup staged fd
    local banner="/etc/vps-manager/banner_${name}.net"
    [[ -f $cfg && ! -L $cfg ]] || return 1
    umask 077
    exec {fd}>/etc/vps-manager/.ssh-banner.lock || return 1
    flock -w 5 "$fd" || return 1
    backup=$(mktemp /etc/ssh/.menussh-backup.XXXXXXXX) || return 1
    staged=$(mktemp /etc/ssh/.menussh-banner.XXXXXXXX) || { rm -f -- "$backup"; return 1; }
    trap 'rm -f -- "$backup" "$staged"' EXIT
    cp -p -- "$cfg" "$backup" && cp -p -- "$cfg" "$staged" || return 1
    # Retire apenas o bloco exato criado pelo Manager, nunca um Match parecido.
    awk -v match="Match User $name" -v banner="Banner $banner" '
        pending {
            pending=0
            if ($0==banner) next
            print match
        }
        $0==match {pending=1; next}
        {print}
        END {if (pending) print match}
    ' "$backup" > "$staged" || return 1
    if ! cmp -s "$cfg" "$staged"; then
        sshd -t -f "$staged" && mv -fT -- "$staged" "$cfg" || return 1
        if ! { systemctl reload ssh.service || systemctl reload sshd.service; }; then
            mv -fT -- "$backup" "$cfg"
            return 1
        fi
    fi
    rm -f -- "$banner"
)

vps_ssh_autokill() {
    local rows name count max uid found=0
    if ! rows=$(vps_ssh_online_rows); then
        vps_ssh_notice error 'Não foi possível consultar as sessões SSH; ninguém foi desconectado.'
        return 1
    fi
    while IFS=$'\t' read -r name count; do
        [[ -n $name ]] && uid=$(vps_ssh_local_uid "$name") || continue
        IFS= read -r max 2>/dev/null < "/etc/vps-manager/limite_$name" || continue
        [[ $max =~ ^[1-9][0-9]{0,4}$ && $count =~ ^[0-9]{1,8}$ ]] || continue
        (( 10#$count > max )) || continue
        found=1
        if pkill -u "$uid" -x 'sshd|sshd-session|dropbear'; then
            printf '%s: %s/%s. Sessões encerradas.\n' "$name" "$count" "$max"
        else
            printf '%s: %s/%s. Nenhuma sessão foi encerrada.\n' "$name" "$count" "$max"
        fi
    done <<< "$rows"
    if (( ! found )); then echo 'Nenhum usuário acima do limite.'; fi
}

vps_ssh_admin_action() {
    local choice=$1 name uid days max expiry reply title marker
    case $choice in
        2) title='ELIMINAR USUÁRIO SSH' ;;
        3) title='RENOVAR USUÁRIO SSH' ;;
        4) [[ ! -t 1 ]] || clear
           vmt_draw_legacy < <(vps_ssh_users_report)
           vps_ssh_pause; return ;;
        5) vps_ssh_online_menu; return ;;
        6) title='ALTERAR LIMITE DE CONEXÕES SSH' ;;
        7) title='BLOQUEAR USUÁRIO SSH' ;;
        8) title='DESBLOQUEAR USUÁRIO SSH' ;;
        9) title='AUTOKILL · DESCONECTAR MULTI-LOGINS' ;;
        *) return 1 ;;
    esac
    vps_ssh_form_start "$title"
    if [[ $choice == 9 ]]; then
        vps_ssh_ask reply 'Encerrar sessões de usuários acima do limite? [s/N]:' || return 0
        [[ $reply =~ ^[sS]([iI][mM])?$ ]] || return 0
        vps_ssh_autokill || :
        vps_ssh_pause
        return
    fi
    vps_ssh_target name uid || return 0
    case $choice in
        2)
            vps_ssh_ask reply "Confirma eliminar $name? [s/N]:" || return 0
            [[ $reply =~ ^[sS]([iI][mM])?$ ]] || return 0
            if userdel -f -- "$name"; then
                rm -f -- "/etc/vps-manager/limite_$name" "/etc/vps-manager/hwid_$name"
                vps_ssh_notice ok 'Usuário eliminado.'
                vps_ssh_remove_banner "$name" || vps_ssh_notice error 'Não foi possível remover o banner do SSH.'
            else
                vps_ssh_notice error 'Não foi possível eliminar o usuário.'
            fi ;;
        3)
            vps_ssh_num days 'Nova validade em dias (0 para voltar):' 3650 || return 0
            if expiry=$(date -d "+$days days" +%F) && chage -E "$expiry" -- "$name"; then
                max=$(cat -- "/etc/vps-manager/limite_$name" 2>/dev/null) || max=1
                [[ $max =~ ^[1-9][0-9]{0,4}$ ]] || max=1
                vps_ssh_notice ok "Usuário renovado até $expiry."
                vps_ssh_create_banner "$name" "$expiry" "$days" "$max" ||
                    vps_ssh_notice error 'Não foi possível atualizar o banner do SSH.'
            else
                vps_ssh_notice error 'Não foi possível renovar o usuário.'
            fi ;;
        6)
            vps_ssh_num max 'Novo limite (0 para voltar):' 65535 || return 0
            marker="/etc/vps-manager/limite_$name"
            if [[ ! -L $marker && ( ! -e $marker || -f $marker ) ]] &&
                (umask 077; printf '%s\n' "$max" > "$marker"); then
                vps_ssh_notice ok "Limite atualizado: $max conexões."
            else vps_ssh_notice error 'Não foi possível salvar o limite.'; fi ;;
        7)
            if usermod -L -- "$name"; then
                pkill -u "$uid" -x 'sshd|sshd-session|dropbear' || :
                vps_ssh_notice ok 'Usuário bloqueado.'
            else vps_ssh_notice error 'Não foi possível bloquear o usuário.'; fi ;;
        8)
            if usermod -U -- "$name"; then vps_ssh_notice ok 'Usuário desbloqueado.'
            else vps_ssh_notice error 'Não foi possível desbloquear o usuário.'; fi ;;
    esac
    vps_ssh_pause
}
