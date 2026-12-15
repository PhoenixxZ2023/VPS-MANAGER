#!/usr/bin/env bash
menu_wsproxy() {
while true; do
clear
local is_running=0
systemctl is-active --quiet wsproxy.service 2>/dev/null && is_running=1
[ "$is_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -c '\.ws')" -gt 0 ] && is_running=1
[ "$is_running" -eq 0 ] && ps x 2>/dev/null | grep -w "wsproxy.py" | grep -v grep >/dev/null 2>&1 && is_running=1

local WS_PORT=""
[ -f /etc/vps-manager/wsproxy_port ] && WS_PORT=$(cat /etc/vps-manager/wsproxy_port)
[ -z "$WS_PORT" ] && WS_PORT=$(grep -oE "wsproxy\.py [0-9]+" /etc/autostart 2>/dev/null | awk '{print $2}' | head -1)
[ -z "$WS_PORT" ] && WS_PORT="${T[No configurado]:-No configurado}"

local WS_MSG=""
[ -f /etc/vps-manager/wsproxy_msg ] && WS_MSG=$(cat /etc/vps-manager/wsproxy_msg)
[ -z "$WS_MSG" ] && WS_MSG=$(grep -oP "HTTP/1.1 101 \K[^\r]+" /etc/vps-manager/wsproxy.py 2>/dev/null | head -1)
[ -z "$WS_MSG" ] && WS_MSG="internet premium"

local IP=$(curl -s --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}')

$(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          🌐 ${T[GESTIÓN DE WSPROXY (WebSocket]:-GESTIÓN DE WSPROXY (WebSocket})      ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"

    if [ "$is_running" -gt 0 ]; then
        echo -e "  ${T[Estado]:-Estado}: ${C_GREEN}✅ ${T[ACTIVO]:-ACTIVO}${C_RST}"
        echo -e "  ${T[Puerto]:-Puerto}: ${C_NEON_YELLOW}$WS_PORT${C_RST}"
        echo -e "  ${T[Mensaje]:-Mensaje}: ${C_NEON_YELLOW}$WS_MSG${C_RST}"
    #    echo -e "  URL: ${C_NEON_YELLOW}ws://$IP:$WS_PORT${C_RST}"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${C_NEON_YELLOW}1.${C_RST} ⏹️ ${T[Detener y Desactivar WebSocket]:-Detener y Desactivar WebSocket}"
        echo -e "  ${C_NEON_YELLOW}2.${C_RST} 🔄 ${T[Reiniciar Servicio]:-Reiniciar Servicio}"
        echo -e "  ${C_NEON_YELLOW}3.${C_RST} 🔌 ${T[Cambiar Puerto de Escucha]:-Cambiar Puerto de Escucha}"
        echo -e "  ${C_NEON_YELLOW}4.${C_RST} 💬 ${T[Cambiar Mensaje HTTP]:-Cambiar Mensaje HTTP}"
    else
        echo -e "  ${T[Estado]:-Estado}: ${C_RED}❌ ${T[INACTIVO]:-INACTIVO}${C_RST}"
        echo -e "  ${T[Puerto]:-Puerto}: ${C_NEON_YELLOW}$WS_PORT${C_RST}"
        echo -e "  ${T[Mensaje]:-Mensaje}: ${C_NEON_YELLOW}$WS_MSG${C_RST}"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🚀 ${T[Instalar e Iniciar WebSocket]:-Instalar e Iniciar WebSocket}"
    fi

    echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Anterior]:-Volver al Menú Anterior}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "${T[Seleccione una opción]:-Seleccione una opción}: " ws_opt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice ws_opt; fi

case $ws_opt in
1)
    if [ "$is_running" -gt 0 ]; then
        echo -e "${C_YELLOW}[+] ${T[Desactivando WebSocket]:-Desactivando WebSocket}...${C_RST}"
        systemctl stop wsproxy.service 2>/dev/null
        systemctl disable wsproxy.service 2>/dev/null
        rm -f /etc/systemd/system/wsproxy.service
        systemctl daemon-reload 2>/dev/null
        for pidproxy in $(screen -ls 2>/dev/null | grep "\.ws" | awk '{print $1}'); do
            screen -r -S "$pidproxy" -X quit 2>/dev/null
        done
        screen -wipe >/dev/null 2>&1
        sed -i '/wsproxy.py/d' /etc/autostart 2>/dev/null
        echo -e "${C_GREEN}[✔] ${T[WebSocket desactivado correctamente]:-WebSocket desactivado correctamente}.${C_RST}"
    else
        clear
        echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
        echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          ${T[INICIANDO WEBSOCKET PROXY]:-INICIANDO WEBSOCKET PROXY}             ${C_NEON_BLUE} ${C_RST}"
        echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
        
        echo -ne "${C_YELLOW}${T[¿Qué puerto quieres usar]:-¿Qué puerto quieres usar}? (1-65535): ${C_RST}"
        read porta
        
        if [[ ! "$porta" =~ ^[0-9]+$ ]] || [ "$porta" -lt 1 ] || [ "$porta" -gt 65535 ]; then
            echo -e "${C_RED}[!] ${T[Puerto no válido]:-Puerto no válido}.${C_RST}"
            sleep 2
            continue
        fi
        
        if ss -lntp 2>/dev/null | grep -q ":$porta "; then
            local svc=$(ss -lntp 2>/dev/null | grep ":$porta " | awk '{print $NF}' | cut -d'"' -f2)
            echo -e "${C_RED}[!] ${T[El puerto]:-El puerto} $porta ${T[ya está en uso por]:-ya está en uso por}: $svc${C_RST}"
            sleep 3
            continue
        fi
        
        echo -e "${C_YELLOW}[+] ${T[Instalando dependencias (Python]:-Instalando dependencias (Python}3)...${C_RST}"
        apt-get update -y >/dev/null 2>&1
        apt-get install python3 screen -y >/dev/null 2>&1
        
        echo -e "${C_YELLOW}[+] ${T[Descargando wsproxy.py]:-Descargando wsproxy.py}...${C_RST}"
        mkdir -p /etc/vps-manager
        wget -qO /etc/vps-manager/wsproxy.py https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/wsproxy.py
        
        if [ ! -f /etc/vps-manager/wsproxy.py ]; then
            echo -e "${C_RED}[!] ${T[Error al descargar wsproxy.py]:-Error al descargar wsproxy.py}.${C_RST}"
            sleep 3
            continue
        fi
        
        echo "$porta" > /etc/vps-manager/wsproxy_port
        
        cat > /etc/systemd/system/wsproxy.service << EOF
[Unit]
Description=VPS-Manager WSProxy (WebSocket Proxy)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /etc/vps-manager/wsproxy.py -b 0.0.0.0 -p $porta
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
        
        sed -i '/wsproxy.py/d' /etc/autostart 2>/dev/null
        
        systemctl daemon-reload
        systemctl enable wsproxy.service >/dev/null 2>&1
        systemctl restart wsproxy.service
        
        if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "active"; then
            ufw allow "$porta/tcp" >/dev/null 2>&1
        fi
        
        echo -e "${C_GREEN}[✔] ${T[WebSocket activado con systemd (se reinicia al arrancar el VPS]:-WebSocket activado con systemd (se reinicia al arrancar el VPS}).${C_RST}"
        echo -e "${C_CYAN}URL: ws://$IP:$porta${C_RST}"
    fi
    read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
    ;;
2)
    if [ "$is_running" -gt 0 ]; then
        echo -e "${C_YELLOW}[+] ${T[Reiniciando WebSocket]:-Reiniciando WebSocket}...${C_RST}"
        systemctl restart wsproxy.service
        echo -e "${C_GREEN}[✔] ${T[Servicio reiniciado]:-Servicio reiniciado}.${C_RST}"
    else
        echo -e "${C_RED}[!] ${T[WebSocket no está activo]:-WebSocket no está activo}.${C_RST}"
    fi
    read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
    ;;
3)
    if [ "$is_running" -gt 0 ]; then
        echo -ne "${C_YELLOW}${T[Nuevo puerto]:-Nuevo puerto} (1-65535): ${C_RST}"
        read new_port
        
        if [[ "$new_port" =~ ^[0-9]+$ ]] && [ "$new_port" -ge 1 ] && [ "$new_port" -le 65535 ]; then
            if ss -lntp 2>/dev/null | grep -q ":$new_port "; then
                echo -e "${C_RED}[!] ${T[El puerto]:-El puerto} $new_port ${T[ya está en uso]:-ya está en uso}.${C_RST}"
            else
                sed -i "s|ExecStart=.*|ExecStart=/usr/bin/python3 /etc/vps-manager/wsproxy.py -b 0.0.0.0 -p $new_port|" /etc/systemd/system/wsproxy.service
                echo "$new_port" > /etc/vps-manager/wsproxy_port
                
                if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "active"; then
                    ufw delete allow "$WS_PORT/tcp" >/dev/null 2>&1
                    ufw allow "$new_port/tcp" >/dev/null 2>&1
                fi
                
                systemctl daemon-reload
                systemctl restart wsproxy.service
                
                echo -e "${C_GREEN}[✔] ${T[Puerto cambiado a]:-Puerto cambiado a} $new_port.${C_RST}"
            fi
        else
            echo -e "${C_RED}[!] ${T[Puerto inválido]:-Puerto inválido}.${C_RST}"
        fi
    else
        echo -e "${C_RED}[!] ${T[WebSocket no está activo. Actívalo primero]:-WebSocket no está activo. Actívalo primero}.${C_RST}"
    fi
    read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
    ;;
4)
    if [ "$is_running" -gt 0 ]; then
        local current_msg=$(grep -oP "HTTP/1.1 101 \K[^\r]+" /etc/vps-manager/wsproxy.py 2>/dev/null | head -1)
        [ -z "$current_msg" ] && current_msg="Servidor Premium"
        
        echo -e "${C_CYAN}${T[Mensaje actual]:-Mensaje actual}: ${C_YELLOW}$current_msg${C_RST}"
        echo -ne "${C_YELLOW}${T[Nuevo mensaje HTTP (sin espacios especiales]:-Nuevo mensaje HTTP (sin espacios especiales}): ${C_RST}"
        read new_msg
        
        if [ -z "$new_msg" ]; then
            echo -e "${C_RED}[!] ${T[Mensaje vacío. Cancelado]:-Mensaje vacío. Cancelado}.${C_RST}"
        else
            sed -i "s|HTTP/1.1 101 [^\r]*\\\\r|HTTP/1.1 101 $new_msg\\\\r|" /etc/vps-manager/wsproxy.py
            echo "$new_msg" > /etc/vps-manager/wsproxy_msg
            systemctl restart wsproxy.service
            
            echo -e "${C_GREEN}[✔] ${T[Mensaje HTTP cambiado a]:-Mensaje HTTP cambiado a}: $new_msg${C_RST}"
            echo -e "${C_CYAN}${T[Nota: Algunas apps pueden requerir mensajes específicos como]:-Nota: Algunas apps pueden requerir mensajes específicos como} 'internet premium' ${T[o]:-o} 'SSHPLUS'.${C_RST}"
        fi
    else
        echo -e "${C_RED}[!] ${T[WebSocket no está activo. Actívalo primero]:-WebSocket no está activo. Actívalo primero}.${C_RST}"
    fi
    read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
    ;;
0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}
