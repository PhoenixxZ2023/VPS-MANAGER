#!/usr/bin/env bash
menu_checkuser() {
local min_port=${CHECKUSER_MIN_PORT:-1}
mkdir -p /etc/vps-manager
local check_file_exists=$( [ -f /etc/vps-manager/check.py ] && echo "1" || echo "0" )
local check4g_file_exists=$( [ -f /etc/vps-manager/4gcheck.py ] && echo "1" || echo "0" )
if [ "$check_file_exists" == "0" ] || [ "$check4g_file_exists" == "0" ]; then
clear
$(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          🛡️ ${T[INSTALAR CHECKUSER AVANZADO]:-INSTALAR CHECKUSER AVANZADO}        ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${T[Se descargarán los siguientes archivos]:-Se descargarán los siguientes archivos}:"
    echo -e "  - ${C_NEON_YELLOW}/etc/vps-manager/check.py${C_RST}"
    echo -e "  - ${C_NEON_YELLOW}/etc/vps-manager/4gcheck.py${C_RST}"
    echo -e "  - ${C_NEON_YELLOW}/bin/check${C_RST}"
    echo -e "  ${T[Además se instalarán]:-Además se instalarán}: ${C_NEON_YELLOW}python3-pip, flask${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🚀 ${T[Instalar archivos de CheckUser]:-Instalar archivos de CheckUser}"
    echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Principal]:-Volver al Menú Principal}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "${T[Seleccione una opción]:-Seleccione una opción}: " inst_opt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice inst_opt; fi
case $inst_opt in
1)
echo -e "${C_YELLOW}[+] ${T[Instalando dependencias (python3-pip, flask]:-Instalando dependencias (python3-pip, flask})...${C_RST}"
apt update -y >/dev/null 2>&1
apt install python3-pip flask -y >/dev/null 2>&1
pip3 install flask >/dev/null 2>&1
echo -e "${C_YELLOW}[+] ${T[Descargando archivos de CheckUser]:-Descargando archivos de CheckUser}...${C_RST}"
wget -qO /etc/vps-manager/check.py https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/check.py
wget -qO /etc/vps-manager/4gcheck.py https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/4gcheck.py
wget -qO /bin/check https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/check
chmod +x /bin/check /etc/vps-manager/check.py /etc/vps-manager/4gcheck.py
echo -e "${C_GREEN}[✔] ${T[Archivos instalados correctamente]:-Archivos instalados correctamente}.${C_RST}"
sleep 2
;;
0) return ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1; return ;;
esac
fi
while true; do
clear
# Estado vía systemd (más fiable)
local is_std_running=0
local is_4g_running=0
systemctl is-active --quiet checkuser.service 2>/dev/null && is_std_running=1
systemctl is-active --quiet checkuser-4g.service 2>/dev/null && is_4g_running=1
# Fallback a screen por si aún queda sesión antigua
[ "$is_std_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -c '\.checkuser')" -gt 0 ] && is_std_running=1
[ "$is_4g_running" -eq 0 ] && [ "$(screen -ls 2>/dev/null | grep -c '\.4gcheck')" -gt 0 ] && is_4g_running=1

local std_status="❌ INACTIVO"
local std_color="$C_RED"
[ "$is_std_running" -gt 0 ] && { std_status="✅ ${T[ACTIVO]:-ACTIVO}"; std_color="$C_GREEN"; }
local status_4g="❌ INACTIVO"
local color_4g="$C_RED"
[ "$is_4g_running" -gt 0 ] && { status_4g="✅ ${T[ACTIVO]:-ACTIVO}"; color_4g="$C_GREEN"; }
$(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          🛡️ ${T[GESTIÓN DE CHECKUSER AVANZADO]:-GESTIÓN DE CHECKUSER AVANZADO}       ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_NEON_YELLOW}1.${C_RST} 👤 ${T[CheckUser (Estándar]:-CheckUser (Estándar}) ......... [ ${std_color}${std_status}${C_RST} ]"
    echo -e "  ${C_NEON_YELLOW}2.${C_RST} 📱 CheckUser (Conecta4G) ........ [ ${color_4g}${status_4g}${C_RST} ]"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Principal]:-Volver al Menú Principal}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "${T[Seleccione una opción]:-Seleccione una opción}: " cu_opt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice cu_opt; fi
case $cu_opt in
1)
if [ "$is_std_running" -gt 0 ]; then
echo -e "${C_YELLOW}[+] ${T[Desactivando CheckUser (Estándar]:-Desactivando CheckUser (Estándar})...${C_RST}"
systemctl stop checkuser.service 2>/dev/null
systemctl disable checkuser.service 2>/dev/null
rm -f /etc/systemd/system/checkuser.service
systemctl daemon-reload 2>/dev/null
# Limpiar restos de screen y autostart antiguos
screen -S checkuser -X quit 2>/dev/null
screen -wipe >/dev/null 2>&1
sed -i '/check\.py/d' /etc/autostart 2>/dev/null
echo -e "${C_GREEN}[✔] ${T[CheckUser (Estándar) desactivado]:-CheckUser (Estándar) desactivado}.${C_RST}"
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
else
clear
echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          ${T[ACTIVAR CHECKUSER (ESTÁNDAR]:-ACTIVAR CHECKUSER (ESTÁNDAR})         ${C_NEON_BLUE} ${C_RST}"
echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
echo -ne "${C_YELLOW}${T[Ingrese el puerto para CheckUser]:-Ingrese el puerto para CheckUser} ($min_port-65535): ${C_RST}"
read porta
if [[ ! "$porta" =~ ^[0-9]+$ ]] || [ "$porta" -lt "$min_port" ] || [ "$porta" -gt 65535 ]; then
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
echo -e "${C_NEON_YELLOW}${T[Seleccione el formato de fecha]:-Seleccione el formato de fecha}:${C_RST}"
echo -e "  ${C_NEON_YELLOW}1.${C_RST} ${T[YYYY/MM/DD (Más común]:-YYYY/MM/DD (Más común})"
echo -e "  ${C_NEON_YELLOW}2.${C_RST} ${T[DD/MM/YYYY]:-DD/MM/YYYY}"
read -p "${T[Opción]:-Opción}: " fmt_opt
local format=1
[ "$fmt_opt" == "2" ] && format=2
echo -e "${C_YELLOW}[+] ${T[Configurando servicio systemd CheckUser (Estándar) en puerto]:-Configurando servicio systemd CheckUser (Estándar) en puerto} $porta...${C_RST}"

# Guardar puerto y formato para referencia
echo "$porta" > /etc/vps-manager/checkuser_port
echo "$format" > /etc/vps-manager/checkuser_format

# Crear unit systemd
cat > /etc/systemd/system/checkuser.service << EOF
[Unit]
Description=VPS-Manager CheckUser (Estándar)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /etc/vps-manager/check.py $porta $format
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable checkuser.service >/dev/null 2>&1
systemctl restart checkuser.service

# Limpiar restos antiguos
sed -i '/check\.py/d' /etc/autostart 2>/dev/null
screen -S checkuser -X quit 2>/dev/null

local IP=$(curl -s --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}')
echo -e "${C_GREEN}[✔] ${T[CheckUser (Estándar) activado con systemd (se reinicia al arrancar el VPS]:-CheckUser (Estándar) activado con systemd (se reinicia al arrancar el VPS}).${C_RST}"
echo -e "${C_CYAN}URL: http://$IP:$porta/checkUser${C_RST}"
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
fi
;;
2)
if [ "$is_4g_running" -gt 0 ]; then
echo -e "${C_YELLOW}[+] ${T[Desactivando CheckUser (Conecta4G]:-Desactivando CheckUser (Conecta4G})...${C_RST}"
systemctl stop checkuser-4g.service 2>/dev/null
systemctl disable checkuser-4g.service 2>/dev/null
rm -f /etc/systemd/system/checkuser-4g.service
systemctl daemon-reload 2>/dev/null
screen -S 4gcheck -X quit 2>/dev/null
screen -wipe >/dev/null 2>&1
sed -i '/4gcheck\.py/d' /etc/autostart 2>/dev/null
echo -e "${C_GREEN}[✔] ${T[CheckUser (Conecta4G) desactivado]:-CheckUser (Conecta4G) desactivado}.${C_RST}"
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
else
clear
echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}          ${T[ACTIVAR CHECKUSER (CONECTA4G]:-ACTIVAR CHECKUSER (CONECTA4G})        ${C_NEON_BLUE} ${C_RST}"
echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
echo -ne "${C_YELLOW}${T[Ingrese el puerto para CheckUser 4G]:-Ingrese el puerto para CheckUser 4G} (1024-65535): ${C_RST}"
read porta
if [[ ! "$porta" =~ ^[0-9]+$ ]] || [ "$porta" -lt 1024 ] || [ "$porta" -gt 65535 ]; then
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
echo -e "${C_YELLOW}[+] ${T[Configurando servicio systemd CheckUser (Conecta4G) en puerto]:-Configurando servicio systemd CheckUser (Conecta4G) en puerto} $porta...${C_RST}"

echo "$porta" > /etc/vps-manager/checkuser4g_port

cat > /etc/systemd/system/checkuser-4g.service << EOF
[Unit]
Description=VPS-Manager CheckUser (Conecta4G)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /etc/vps-manager/4gcheck.py $porta
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable checkuser-4g.service >/dev/null 2>&1
systemctl restart checkuser-4g.service

sed -i '/4gcheck\.py/d' /etc/autostart 2>/dev/null
screen -S 4gcheck -X quit 2>/dev/null

local IP=$(curl -s --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}')
echo -e "${C_GREEN}[✔] ${T[CheckUser (Conecta4G) activado con systemd (se reinicia al arrancar el VPS]:-CheckUser (Conecta4G) activado con systemd (se reinicia al arrancar el VPS}).${C_RST}"
echo -e "${C_CYAN}URL: http://$IP:$porta/checkUser${C_RST}"
read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..."
fi
;;
0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}

menu_checkuser_multi() {
local CHKM_DIR="/etc/vps-manager/checkuser"
local CHKM_UNIT="/etc/systemd/system/checkuser-multi.service"
local CHKM_OLD="/etc/systemd/system/checkuser.service"
local CHKM_PORT_FILE="/etc/vps-manager/checkuser_multi_port"
# Migrar instalación antigua (checkuser.service -> checkuser-multi.service)
if [ -f "$CHKM_OLD" ] && grep -q "Multi-App" "$CHKM_OLD" 2>/dev/null; then
    systemctl stop checkuser 2>/dev/null
    systemctl disable checkuser 2>/dev/null
    mv "$CHKM_OLD" "$CHKM_UNIT"
    systemctl daemon-reload
    systemctl enable checkuser-multi >/dev/null 2>&1
    systemctl restart checkuser-multi 2>/dev/null
fi
while true; do
clear
local is_installed=0 is_running=0 CHKM_PORT="${T[No configurado]:-No configurado}"
if [ -f "$CHKM_DIR/check.py" ] && [ -f "$CHKM_UNIT" ]; then
    is_installed=1
    CHKM_PORT=$(grep -m1 -oE 'def run\(port=[0-9]+' "$CHKM_DIR/check.py" | grep -oE '[0-9]+')
    [ -z "$CHKM_PORT" ] && CHKM_PORT=$(cat "$CHKM_PORT_FILE" 2>/dev/null || echo "5432")
    systemctl is-active --quiet checkuser-multi 2>/dev/null && is_running=1
fi

$(declare -F vmt_draw_legacy >/dev/null && printf vmt_draw_legacy || printf cat) < <(
    echo -e "${C_NEON_BLUE}╔══════════════════════════════════════════════╗${C_RST}"
    echo -e "${C_NEON_BLUE} ${C_NEON_GREEN}        👥 ${T[GESTIÓN CHECKUSER MULTI-APP]:-GESTIÓN CHECKUSER MULTI-APP}         ${C_NEON_BLUE} ${C_RST}"
    echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
    if [ "$is_installed" -eq 1 ]; then
        if [ "$is_running" -eq 1 ]; then
            echo -e "  ${T[Estado]:-Estado}: ${C_GREEN}✅ ${T[ACTIVO]:-ACTIVO}${C_RST}"
        else
            echo -e "  ${T[Estado]:-Estado}: ${C_RED}⏹️ ${T[DETENIDO]:-DETENIDO}${C_RST}"
        fi
        echo -e "  ${T[Puerto]:-Puerto}: ${C_NEON_YELLOW}${CHKM_PORT}${C_RST}"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🔌 ${T[Cambiar Puerto]:-Cambiar Puerto}"
        if [ "$is_running" -eq 1 ]; then
            echo -e "  ${C_NEON_YELLOW}2.${C_RST} ⏹️ ${T[Detener Servicio]:-Detener Servicio}"
        else
            echo -e "  ${C_NEON_YELLOW}2.${C_RST} ▶️ ${T[Iniciar Servicio]:-Iniciar Servicio}"
        fi
        echo -e "  ${C_NEON_YELLOW}3.${C_RST} 🔄 ${T[Reiniciar Servicio]:-Reiniciar Servicio}"
        echo -e "  ${C_NEON_YELLOW}4.${C_RST} 🗑️ ${T[Desinstalar CheckUser Multi-App]:-Desinstalar CheckUser Multi-App}"
    else
        echo -e "  ${T[Estado]:-Estado}: ${C_RED}❌ ${T[NO INSTALADO]:-NO INSTALADO}${C_RST}"
        echo -e "${C_NEON_BLUE}╠══════════════════════════════════════════════╣${C_RST}"
        echo -e "  ${C_NEON_YELLOW}1.${C_RST} 🚀 ${T[Instalar CheckUser Multi-App]:-Instalar CheckUser Multi-App}"
    fi
    echo -e "  ${C_RED}0.${C_RST} 🔙 ${T[Volver al Menú Principal]:-Volver al Menú Principal}"
    echo -e "${C_NEON_BLUE}╚══════════════════════════════════════════════╝${C_RST}"
)
read -p "${T[Seleccione una opción]:-Seleccione una opción}: " chkm_opt || return 0
if declare -F vmt_normalize_choice >/dev/null; then vmt_normalize_choice chkm_opt; fi

if [ "$is_installed" -eq 0 ]; then
    case $chkm_opt in
    1)
        clear
        echo -e "${C_YELLOW}[+] ${T[Descargando CheckUser (Multi-App]:-Descargando CheckUser (Multi-App})...${C_RST}"
        if wget -qO /tmp/checkuser.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/checkuser.sh && [ -s /tmp/checkuser.sh ]; then
            chmod +x /tmp/checkuser.sh && bash /tmp/checkuser.sh
        else
            echo -e "${C_RED}[!] ${T[No se pudo descargar checkuser.sh. Revisa tu conexión o la ruta en GitHub]:-No se pudo descargar checkuser.sh. Revisa tu conexión o la ruta en GitHub}.${C_RST}"
            sleep 3
        fi ;;
    0) break ;;
    *) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
    esac
    continue
fi

case $chkm_opt in
1)
    echo -ne "${C_YELLOW}${T[Nuevo puerto]:-Nuevo puerto} (1-65535): ${C_RST}"
    read nuevo
    if [[ ! "$nuevo" =~ ^[0-9]+$ ]] || [ "$nuevo" -lt 1 ] || [ "$nuevo" -gt 65535 ]; then
        echo -e "${C_RED}[!] ${T[Puerto no válido]:-Puerto no válido}.${C_RST}"; sleep 2; continue
    fi
    if [ "$nuevo" = "$CHKM_PORT" ]; then
        echo -e "${C_YELLOW}[!] ${T[Ya está usando el puerto]:-Ya está usando el puerto} $nuevo.${C_RST}"; sleep 2; continue
    fi
    if ss -lntp 2>/dev/null | grep -q ":$nuevo "; then
        local svc=$(ss -lntp 2>/dev/null | grep ":$nuevo " | awk '{print $NF}' | cut -d'"' -f2 | head -n1)
        echo -e "${C_RED}[!] ${T[El puerto]:-El puerto} $nuevo ${T[ya está en uso por]:-ya está en uso por}: $svc${C_RST}"; sleep 3; continue
    fi
    cp "$CHKM_DIR/check.py" "$CHKM_DIR/check.py.bak"
    sed -i -E "s/def run\(port=[0-9]+\)/def run(port=${nuevo})/" "$CHKM_DIR/check.py"
    # Firewall: abrir el nuevo y cerrar el anterior
    iptables -D INPUT -p tcp --dport "$CHKM_PORT" -j ACCEPT 2>/dev/null
    iptables -D INPUT -p tcp --dport "$nuevo" -j ACCEPT 2>/dev/null
    iptables -I INPUT -p tcp --dport "$nuevo" -j ACCEPT 2>/dev/null
    iptables-save > /etc/iptables.up.rules 2>/dev/null
    ufw allow "$nuevo"/tcp >/dev/null 2>&1
    ufw delete allow "$CHKM_PORT"/tcp >/dev/null 2>&1
    systemctl restart checkuser-multi 2>/dev/null
    sleep 1
    if systemctl is-active --quiet checkuser-multi 2>/dev/null; then
        echo "$nuevo" > "$CHKM_PORT_FILE"
        rm -f "$CHKM_DIR/check.py.bak"
        echo -e "${C_GREEN}[✔] ${T[Puerto cambiado a]:-Puerto cambiado a} $nuevo ${T[y servicio reiniciado]:-y servicio reiniciado}.${C_RST}"
    else
        mv "$CHKM_DIR/check.py.bak" "$CHKM_DIR/check.py"
        iptables -D INPUT -p tcp --dport "$nuevo" -j ACCEPT 2>/dev/null
        iptables -I INPUT -p tcp --dport "$CHKM_PORT" -j ACCEPT 2>/dev/null
        systemctl restart checkuser-multi 2>/dev/null
        echo -e "${C_RED}[!] ${T[No arrancó con el nuevo puerto. Se restauró el puerto]:-No arrancó con el nuevo puerto. Se restauró el puerto} $CHKM_PORT.${C_RST}"
    fi
    read -p "${T[Presione Enter para continuar]:-Presione Enter para continuar}..." ;;
2)
    if [ "$is_running" -eq 1 ]; then
        systemctl stop checkuser-multi 2>/dev/null
        echo -e "${C_GREEN}[✔] ${T[CheckUser Multi-App detenido]:-CheckUser Multi-App detenido}.${C_RST}"
    else
        systemctl start checkuser-multi 2>/dev/null
        sleep 1
        systemctl is-active --quiet checkuser-multi 2>/dev/null \
            && echo -e "${C_GREEN}[✔] CheckUser Multi-App iniciado.${C_RST}" \
            || echo -e "${C_RED}[!] ${T[No se pudo iniciar. Revisa: journalctl -u checkuser-multi]:-No se pudo iniciar. Revisa: journalctl -u checkuser-multi}${C_RST}"
    fi
    sleep 2 ;;
3)
    systemctl restart checkuser-multi 2>/dev/null
    sleep 1
    systemctl is-active --quiet checkuser-multi 2>/dev/null \
        && echo -e "${C_GREEN}[✔] CheckUser Multi-App reiniciado.${C_RST}" \
        || echo -e "${C_RED}[!] ${T[No se pudo reiniciar. Revisa: journalctl -u checkuser-multi]:-No se pudo reiniciar. Revisa: journalctl -u checkuser-multi}${C_RST}"
    sleep 2 ;;
4)
    read -p "⚠️ ${T[¿Desinstalar CheckUser Multi-App (puerto]:-¿Desinstalar CheckUser Multi-App (puerto} $CHKM_PORT)? (s/n): " conf_chkm
    if [[ "$conf_chkm" == "s" || "$conf_chkm" == "S" ]]; then
        echo -e "${C_YELLOW}[+] ${T[Desinstalando CheckUser Multi-App]:-Desinstalando CheckUser Multi-App}...${C_RST}"
        systemctl stop checkuser-multi 2>/dev/null
        systemctl disable checkuser-multi 2>/dev/null
        rm -f "$CHKM_UNIT"
        systemctl daemon-reload
        rm -rf "$CHKM_DIR"
        rm -f "$CHKM_PORT_FILE"
        iptables -D INPUT -p tcp --dport "$CHKM_PORT" -j ACCEPT 2>/dev/null
        iptables-save > /etc/iptables.up.rules 2>/dev/null
        ufw delete allow "$CHKM_PORT"/tcp >/dev/null 2>&1
        echo -e "${C_GREEN}[✔] ${T[CheckUser Multi-App desinstalado correctamente]:-CheckUser Multi-App desinstalado correctamente}.${C_RST}"
    else
        echo -e "${C_YELLOW}[!] ${T[Cancelado]:-Cancelado}.${C_RST}"
    fi
    sleep 2 ;;
0) break ;;
*) echo -e "${C_RED}[!] ${T[Opción inválida]:-Opción inválida}.${C_RST}"; sleep 1 ;;
esac
done
}
