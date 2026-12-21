#!/usr/bin/env bash
set -euo pipefail

WORK_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SCRIPT_FILE="$WORK_DIR/$(basename -- "${BASH_SOURCE[0]}")"
SYSTEMD_DIR=/etc/systemd/system
SERVICE=slowdns.service
ENV_FILE="$WORK_DIR/slowdns.env"
KEY_FILE="$WORK_DIR/server.key"
BINARY=""
UDP_ADDR=""
DOMAIN=""
UPSTREAM=127.0.0.1:22
EXTRA_ARGS=""
DIRECT_IP=""
INTERFACE=""
DIRECT_BINDINGS=""
LISTENER_BINDINGS=""
TEMP_DIR=""

fail() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

help() {
	cat <<EOF
Instalador do SlowDNS

Uso: bash $SCRIPT_FILE [install|uninstall]
  Sem argumento Exibe o menu Instalar / Desinstalar.
  install       Instala ou reinicia usando a configuração e as chaves salvas.
  uninstall     Remove o serviço e mantém a configuração, as chaves e o binário.
  -h, -help, --help
                Exibe esta ajuda sem fazer alterações.

Exemplos:
  sudo bash $SCRIPT_FILE install
  sudo bash $SCRIPT_FILE uninstall

Coloque o binário slowdns junto deste instalador. É necessário Linux com systemd.
Configuração: $ENV_FILE
Chaves:       $WORK_DIR/server.key e $WORK_DIR/server.pub

Na primeira instalação, informe o IP de escuta, a porta UDP (53), o domínio e o destino.
Use auto (padrão) para IPv4 e IPv6 disponíveis ou informe um IP da VPS.
O modo direto em UDP 53 usa regras NOTRACK do iptables/ip6tables restritas a esses endereços.
As regras são removidas quando o serviço para. Outros serviços continuam em execução.
Outras portas não usam NOTRACK. Não são adicionadas regras de NAT nem de liberação no firewall.
Libere a porta UDP escolhida no seu firewall e configure a delegação DNS.
Mantenha este instalador no mesmo local enquanto o serviço estiver instalado.
EOF
}

ask() {
	local answer
	read -r -p "$1 [$2]: " answer || fail "Entrada cancelada"
	printf -v "$3" '%s' "${answer:-$2}"
}

check_host() {
	[ "$(id -u)" = 0 ] || fail "Execute com sudo bash $SCRIPT_FILE"
	[ "$(uname -s)" = Linux ] || fail "Este instalador requer Linux com systemd"
	local command
	for command in systemctl ss ip install stat; do
		command -v "$command" >/dev/null || fail "Comando obrigatório não encontrado: $command"
	done
	[[ "$SCRIPT_FILE" =~ ^/[A-Za-z0-9_./-]+$ ]] || fail "Use um caminho de instalação sem espaços nem caracteres especiais"
}

check_owned_files() {
	local file owner mode
	for file in "$@"; do
		[ ! -L "$file" ] || fail "Use arquivos regulares, não links simbólicos, na pasta de instalação"
		[ -e "$file" ] || continue
		read -r owner mode <<< "$(stat -Lc '%u %a' "$file")"
		[[ "$owner" = 0 && "$mode" =~ ^[0-7]{3,4}$ ]] && (( (8#$mode & 022) == 0 )) ||
			fail "A pasta de instalação e os arquivos devem pertencer a root e não permitir gravação por outros usuários"
	done
}

systemd_property() {
	local property="$1" output
	output="$(systemctl show "$SERVICE" --property="$property")" || return 1
	case "$output" in
		"$property="*) printf '%s' "${output#*=}" ;;
		*) return 1 ;;
	esac
}

check_unit() {
	local fragment dropins file="$SYSTEMD_DIR/$SERVICE"
	fragment="$(systemd_property FragmentPath)"
	dropins="$(systemd_property DropInPaths)"
	[ -z "$dropins" ] || fail "O serviço tem arquivos de configuração complementares; revise-os antes de reinstalar"
	[ -z "$fragment" ] || [ "$fragment" = "$file" ] || fail "O serviço existente não foi criado por este instalador"
	[ ! -L "$file" ] || fail "O serviço existente é um link simbólico; revise-o antes de continuar"
	[ ! -f "$file" ] || {
		[ -f "$ENV_FILE" ] || fail "A configuração do serviço existente não foi encontrada"
		grep -Fxq "WorkingDirectory=$WORK_DIR" "$file" && grep -Fxq "EnvironmentFile=$ENV_FILE" "$file" ||
			fail "O serviço existente usa outra pasta de instalação ou configuração"
	}
}

read_config() {
	local name value seen=" "
	# Lê os valores da configuração sem executar o arquivo.
	while IFS='=' read -r name value || [ -n "$name" ]; do
		case "$name" in
			SLOWDNS_BINARY|SLOWDNS_UDP_ADDR|SLOWDNS_DOMAIN|SLOWDNS_UPSTREAM_ADDR|SLOWDNS_PRIVKEY_FILE|SLOWDNS_EXTRA_ARGS|SLOWDNS_DIRECT_IPV4|SLOWDNS_DIRECT_INTERFACE|SLOWDNS_DIRECT_BINDINGS) ;;
			*) continue ;;
		esac
		[[ "$seen" != *" $name "* ]] || fail "Parâmetro duplicado: $name"
		seen+="$name "
		case "$value" in \"*\"|\'*\') value="${value:1:${#value}-2}" ;; esac
		case "$value" in *[\"\'\\\$\`%]*|*[[:cntrl:]]*) fail "Valor não aceito para $name; a configuração não foi alterada" ;; esac
		case "$name" in
			SLOWDNS_BINARY) BINARY="$value" ;; SLOWDNS_UDP_ADDR) UDP_ADDR="$value" ;;
			SLOWDNS_DOMAIN) DOMAIN="$value" ;; SLOWDNS_UPSTREAM_ADDR) UPSTREAM="$value" ;;
			SLOWDNS_PRIVKEY_FILE) KEY_FILE="$value" ;; SLOWDNS_EXTRA_ARGS) EXTRA_ARGS="$value" ;;
			SLOWDNS_DIRECT_IPV4) DIRECT_IP="$value" ;; SLOWDNS_DIRECT_INTERFACE) INTERFACE="$value" ;;
			SLOWDNS_DIRECT_BINDINGS) DIRECT_BINDINGS="$value" ;;
		esac
	done < "$ENV_FILE"
	case "$KEY_FILE" in /*) ;; *) KEY_FILE="$WORK_DIR/$KEY_FILE" ;; esac
	[ -s "$KEY_FILE" ] || fail "A chave privada existente está ausente ou vazia; nenhuma substituta foi criada"
}

new_config() {
	local address port
	ask 'IP de escuta (auto = IPv4 e IPv6 disponíveis)' auto address
	ask 'Porta UDP' 53 port
	ask 'Domínio do SlowDNS' '' DOMAIN
	ask 'Destino SSH' "$UPSTREAM" UPSTREAM
	case "$address" in auto) address="" ;; \[*\]) ;; *:*) address="[$address]" ;; esac
	UDP_ADDR="$address:$port"
}

address_bindings() {
	local host="${1%:*}" family rows query=()
	host="${host#\[}"; host="${host%\]}"
	case "$host" in ''|0.0.0.0|::) host="" ;; esac
	for family in 4 6; do
		query=(-o -"$family" address show scope global)
		if [ -n "$host" ]; then
			if [[ "$host" == *:* ]]; then
				[ "$family" = 6 ] || continue
				[[ "$host" =~ ^[A-Fa-f0-9:.]+$ ]] || return 1
				query+=(to "$host/128")
			else
				[ "$family" = 4 ] || continue
				[[ "$host" =~ ^[0-9.]+$ ]] || return 1
				query+=(to "$host/32")
			fi
		fi
		rows="$(ip "${query[@]}")" || return 1
		printf '%s\n' "$rows" | awk '
			($3=="inet" || $3=="inet6") && $0 !~ / (tentative|dadfailed) / {
				sub(/@.*/, "", $2); split($4, addr, "/"); print addr[1] "," $2
			}'
	done
}

prepare_listener() {
	local host="${UDP_ADDR%:*}" address port="${UDP_ADDR##*:}"
	LISTENER_BINDINGS="$(address_bindings "$UDP_ADDR" | sort -u)" || fail "Não foi possível verificar os endereços de escuta"
	[ -n "$LISTENER_BINDINGS" ] || fail "Escolha um IP atribuído à VPS (não use endereços de loopback nem link-local)"
	LISTENER_BINDINGS="${LISTENER_BINDINGS//$'\n'/ }"
	[ ! -f "$ENV_FILE" ] || return 0
	port="$((10#$port))"
	case "$host" in ''|0.0.0.0|'[::]') UDP_ADDR=":$port" ;;
		*) address="${LISTENER_BINDINGS%%,*}"
			case "$address" in *:*) UDP_ADDR="[$address]:$port" ;; *) UDP_ADDR="$address:$port" ;; esac ;;
	esac
	[ "$port" != 53 ] || DIRECT_BINDINGS="$LISTENER_BINDINGS"
}

resolve_binary() {
	local arch
	if [ -z "$BINARY" ]; then
		BINARY=slowdns
		if [ ! -f "$WORK_DIR/$BINARY" ]; then
			case "$(uname -m)" in
				x86_64) arch=amd64 ;; i?86) arch=386 ;; aarch64|arm64) arch=arm64 ;; armv7l) arch=arm ;;
				*) fail "Arquitetura Linux não compatível" ;;
			esac
			BINARY="slowdns-$arch"
		fi
	fi
	case "$BINARY" in slowdns|slowdns-386|slowdns-amd64|slowdns-arm|slowdns-arm64) ;;
		*) fail "Use um binário slowdns compatível com a arquitetura da VPS" ;;
	esac
	[ -f "$WORK_DIR/$BINARY" ] || fail "Coloque o binário slowdns da arquitetura da VPS junto do instalador"
}

check_endpoint() {
	local host="${2%:*}" port="${2##*:}"
	[[ "$2" == *:* && "$port" =~ ^[0-9]{1,5}$ ]] || fail "Use o formato endereço:porta para $1"
	(( 10#$port >= 1 && 10#$port <= 65535 )) || fail "A porta de $1 deve estar entre 1 e 65535"
	[[ "$host" =~ ^[A-Za-z0-9.-]*$ || "$host" =~ ^\[[A-Fa-f0-9:.]+\]$ ]] || fail "Endereço inválido para $1"
	[ "$1" != upstream ] || [ -n "$host" ] || fail "O endereço de destino está vazio"
}

check_config() {
	check_endpoint UDP "$UDP_ADDR"
	check_endpoint upstream "$UPSTREAM"
	local label labels name="${DOMAIN%.}"
	[ -n "$name" ] && [ "${#name}" -le 253 ] || fail "Domínio inválido"
	case "$name" in .*|*.|*..*|t.example.com) fail "Informe seu domínio SlowDNS" ;; esac
	IFS=. read -r -a labels <<< "$name"
	for label in "${labels[@]}"; do
		[[ "$label" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]] || fail "Rótulo de domínio inválido"
	done
	[[ "$KEY_FILE" == "$WORK_DIR/"* && "$KEY_FILE" =~ ^/[A-Za-z0-9_./-]+$ ]] || fail "Mantenha a chave privada na pasta de instalação"
	case "$KEY_FILE" in */../*) fail "Caminho inválido para a chave privada" ;; esac
	case " $EXTRA_ARGS " in *" -udp"*|*" --udp"*|*" -privkey"*|*" --privkey"*|*" -gen-key"*|*" --gen-key"*)
		fail "Configure o endereço de escuta e a chave privada nos campos próprios, não em SLOWDNS_EXTRA_ARGS" ;;
	esac
	if [ -e "$KEY_FILE" ]; then
		[ -s "$KEY_FILE" ] || fail "A chave privada está vazia; o arquivo não foi alterado"
	elif [ -e "$WORK_DIR/server.pub" ]; then
		fail "A chave pública existe sem a chave privada correspondente; o par de chaves não foi substituído"
	fi
}

exec_start() {
	printf 'ExecStart=%s/%s -udp ${SLOWDNS_UDP_ADDR} -privkey-file ${SLOWDNS_PRIVKEY_FILE} $SLOWDNS_EXTRA_ARGS ${SLOWDNS_DOMAIN} ${SLOWDNS_UPSTREAM_ADDR}\n' "$WORK_DIR" "$BINARY"
}

network_hooks() {
	if [ -n "$DIRECT_BINDINGS" ]; then
		printf 'ExecStartPre=+/bin/bash %s __network start bindings ${SLOWDNS_UDP_ADDR} $SLOWDNS_DIRECT_BINDINGS\n' "$SCRIPT_FILE"
		printf 'ExecStopPost=+/bin/bash %s __network stop bindings ${SLOWDNS_UDP_ADDR} $SLOWDNS_DIRECT_BINDINGS\n' "$SCRIPT_FILE"
		return
	fi
	[ -n "$DIRECT_IP" ] || return 0
	printf 'ExecStartPre=+/bin/bash %s __network start %s %s ${SLOWDNS_UDP_ADDR}\n' "$SCRIPT_FILE" "$DIRECT_IP" "$INTERFACE"
	printf 'ExecStopPost=+/bin/bash %s __network stop %s %s\n' "$SCRIPT_FILE" "$DIRECT_IP" "$INTERFACE"
}

check_runtime() {
	local file="$SYSTEMD_DIR/$SERVICE" actual
	if [ -f "$file" ]; then
		actual="$(grep '^ExecStart=' "$file" || true)"
		[ "$actual" = "$(exec_start)" ] || fail "Os argumentos do serviço existente são diferentes; o serviço não foi alterado"
		actual="$(grep -E '^Exec(StartPre|StopPost)=' "$file" || true)"
		[ "$actual" = "$(network_hooks)" ] || fail "As ações de início e parada do serviço existente são diferentes; revise-as antes de reinstalar"
	fi
	[ -n "$DIRECT_IP$INTERFACE$DIRECT_BINDINGS" ] || return 0
	local binding targets="$DIRECT_BINDINGS" bindings=() command checked=" "
	if [ -n "$DIRECT_IP$INTERFACE" ]; then
		[ -z "$targets" ] || fail "Não misture configurações antigas e novas do NOTRACK"
		[[ "$DIRECT_IP" =~ ^[0-9.]+$ && "$UDP_ADDR" = "$DIRECT_IP:53" ]] || fail "Endereço IPv4 inválido para escuta direta"
		targets="$DIRECT_IP,$INTERFACE"
	fi
	[ "${UDP_ADDR##*:}" = 53 ] || fail "NOTRACK requer escuta direta em UDP 53"
	read -r -a bindings <<< "$targets"
	for binding in "${bindings[@]}"; do
		check_binding "$binding"
		[[ " $LISTENER_BINDINGS " == *" $binding "* ]] || fail "O endereço da regra NOTRACK não está atribuído a esta escuta"
		command=iptables; [[ "$binding" != *:* ]] || command=ip6tables
		[[ "$checked" != *" $command "* ]] || continue
		command -v "$command" >/dev/null || fail "O modo direto em UDP 53 requer $command"
		"$command" -w 5 -t raw -S >/dev/null || fail "Não foi possível verificar a tabela raw de $command"
		checked+="$command "
	done
}

listeners() {
	local sockets
	sockets="$(ss -H -O -lunpe "sport = :${UDP_ADDR##*:}")" || return 1
	printf '%s\n' "$sockets" | awk -v host="${UDP_ADDR%:*}" '
		$1=="UNCONN" {address=$4; sub(/:[^:]*$/, "", address)
		if(host=="" || host=="0.0.0.0" || host=="[::]" || address==host ||
		   address=="*" || (address=="0.0.0.0" && host !~ /:/) ||
		   (address=="[::]" && (host ~ /:/ || $0 !~ /v6only:1/))) print}'
}

check_port() {
	local sockets pid line owners
	sockets="$(listeners)" || fail "Não foi possível verificar as portas UDP em escuta"
	[ -n "$sockets" ] || return 0
	pid="$(systemd_property MainPID)"
	[[ "$pid" =~ ^[1-9][0-9]*$ ]] || fail "O endereço UDP $UDP_ADDR já está em uso por outro processo"
	while IFS= read -r line; do
		owners="$(printf '%s\n' "$line" | grep -oE 'pid=[0-9]+' | sort -u)" || owners=""
		[ "$owners" = "pid=$pid" ] || fail "O endereço UDP $UDP_ADDR está em conflito com outro serviço"
	done <<< "$sockets"
}

raw_rule() {
	local action="$1" chain="$2" status
	shift 2
	if "$NET_TOOL" -w 5 -t raw -C "$chain" "$@" 2>/dev/null; then
		[ "$action" = start ] || "$NET_TOOL" -w 5 -t raw -D "$chain" "$@"
	else
		status=$?
		[ "$status" -eq 1 ] || return "$status"
		[ "$action" = stop ] || "$NET_TOOL" -w 5 -t raw -I "$chain" 1 "$@"
	fi
}

network_rules() {
	local action="$1" address="$2" interface="$3" NET_TOOL=iptables marker=slowdns-direct
	[[ "$address" != *:* ]] || NET_TOOL=ip6tables
	raw_rule "$action" PREROUTING -i "$interface" -d "$address" -p udp --dport 53 \
		-m comment --comment "$marker" -j CT --notrack || return $?
	raw_rule "$action" OUTPUT -s "$address" -p udp --sport 53 \
		-m comment --comment "$marker" -j CT --notrack
}

check_binding() {
	[[ "$1" =~ ^[A-Fa-f0-9:.]+,[A-Za-z0-9_][A-Za-z0-9_.:-]*$ ]] || fail "Endereço ou interface NOTRACK inválido"
	case "${1%%,*}" in 0.*|127.*|::|::1) fail "NOTRACK requer um IP da VPS que não seja de loopback" ;; esac
}

network_hook() {
	[ "$#" -ge 3 ] || fail "Argumentos inválidos para a ação de rede"
	local action="$1" listener binding allowed status=0 bindings=()
	case "$action" in start|stop) ;; *) fail "Ação de rede inválida" ;; esac
	if [ "$2" = bindings ]; then
		[ "$#" -gt 3 ] || fail "Faltam os endereços das regras NOTRACK"
		listener="$3"; shift 3; bindings=("$@")
	else
		[ "$#" -le 4 ] || fail "Argumentos inválidos para a ação de rede"
		listener="${4:-$2:53}"; bindings=("$2,$3")
		[ "$action" != start ] || [ "$listener" = "$2:53" ] || fail "A escuta com NOTRACK deve usar o mesmo IP na porta UDP 53"
	fi
	[ "${#bindings[@]}" -gt 0 ] || fail "Faltam os endereços das regras NOTRACK"
	for binding in "${bindings[@]}"; do check_binding "$binding"; done
	if [ "$action" = start ]; then
		[ "${listener##*:}" = 53 ] || fail "NOTRACK requer escuta direta em UDP 53"
		allowed="$(address_bindings "$listener")" || fail "Não foi possível verificar os endereços NOTRACK"
		allowed=" ${allowed//$'\n'/ } "
		for binding in "${bindings[@]}"; do
			[[ "$allowed" == *" $binding "* ]] || fail "O endereço da regra NOTRACK não está atribuído a esta escuta"
		done
	fi
	for binding in "${bindings[@]}"; do
		if network_rules "$action" "${binding%%,*}" "${binding#*,}"; then continue; else status=$?; fi
		if [ "$action" = start ]; then
			for binding in "${bindings[@]}"; do network_rules stop "${binding%%,*}" "${binding#*,}" || true; done
			break
		fi
	done
	return "$status"
}

write_files() {
	if [ ! -f "$KEY_FILE" ]; then
		"$WORK_DIR/$BINARY" -gen-key -privkey-file "$TEMP_DIR/server.key" -pubkey-file "$TEMP_DIR/server.pub"
		install -m 0600 "$TEMP_DIR/server.key" "$KEY_FILE"
		install -m 0644 "$TEMP_DIR/server.pub" "$WORK_DIR/server.pub"
	fi
	if [ ! -f "$ENV_FILE" ]; then
		cat > "$TEMP_DIR/environment" <<EOF
SLOWDNS_BINARY="$BINARY"
SLOWDNS_UDP_ADDR="$UDP_ADDR"
SLOWDNS_PRIVKEY_FILE="$KEY_FILE"
SLOWDNS_DOMAIN="$DOMAIN"
SLOWDNS_UPSTREAM_ADDR="$UPSTREAM"
SLOWDNS_EXTRA_ARGS="$EXTRA_ARGS"
SLOWDNS_DIRECT_IPV4="$DIRECT_IP"
SLOWDNS_DIRECT_INTERFACE="$INTERFACE"
SLOWDNS_DIRECT_BINDINGS="$DIRECT_BINDINGS"
EOF
		install -m 0600 "$TEMP_DIR/environment" "$ENV_FILE"
	fi
	[ ! -f "$SYSTEMD_DIR/$SERVICE" ] || return 0
	cat > "$TEMP_DIR/$SERVICE" <<EOF
[Unit]
Description=Servidor SlowDNS
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=$WORK_DIR
EnvironmentFile=$ENV_FILE
$(exec_start)
$(network_hooks)
Restart=on-failure
RestartSec=5s
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
	install -D -m 0644 "$TEMP_DIR/$SERVICE" "$SYSTEMD_DIR/$SERVICE"
	systemctl daemon-reload
}

verify_listener() {
	local attempt pid sockets binding ready bindings=()
	read -r -a bindings <<< "$LISTENER_BINDINGS"
	for attempt in 1 2 3 4 5; do
		systemctl is-active --quiet "$SERVICE" || fail "O serviço não está ativo; consulte journalctl -u $SERVICE"
		pid="$(systemd_property MainPID)"
		sockets="$(listeners)" || fail "Não foi possível verificar a escuta"
		if [[ "$pid" =~ ^[1-9][0-9]*$ ]]; then
			sockets="$(printf '%s\n' "$sockets" | grep -E "pid=$pid([,)])" || true)"
			ready=true
			for binding in "${bindings[@]}"; do
				family_listener "$binding" "$sockets" || ready=false
			done
			[ "$ready" = false ] || return 0
		fi
		sleep 1
	done
	fail "Não foi possível confirmar a escuta UDP em $UDP_ADDR para todas as famílias de IP selecionadas"
}

install_menu_command() {
	local menu="$WORK_DIR/manage.sh" link=/usr/local/bin/slow-menu target
	[ -f "$menu" ] || return 0
	check_owned_files "$menu"
	chmod 0700 "$menu"
	if [ -L "$link" ]; then
		target="$(readlink -f -- "$link" 2>/dev/null || true)"
		if [ "$target" = "$menu" ]; then
			printf 'O comando slow-menu já está instalado: %s\n' "$link"
		else
			printf 'Aviso: %s aponta para outro local; não foi alterado.\n' "$link" >&2
		fi
	elif [ -e "$link" ]; then
		printf 'Aviso: %s já existe; não foi alterado.\n' "$link" >&2
	else
		if [ ! -d /usr/local/bin ]; then install -d -m 0755 /usr/local/bin; fi
		if ln -s -- "$menu" "$link"; then
			printf 'Comando do menu instalado. Digite slow-menu para abrir.\n'
		else
			printf 'Aviso: não foi possível criar %s.\n' "$link" >&2
		fi
	fi
}

family_listener() {
	local family=4
	[[ "$1" != *:* ]] || family=6
	printf '%s\n' "$2" | awk -v family="$family" -v ip="${1%%,*}" '
		$1=="UNCONN" {
			address=$4; sub(/:[^:]*$/, "", address)
			dual=(address=="*" || address=="[::]") && $0 ~ /v6only:0([[:space:]]|$)/
			if(family==4 && (address==ip || address=="0.0.0.0" || dual)) ok=1
			if(family==6 && (address=="[" ip "]" || address=="[::]" || dual)) ok=1
		} END {exit !ok}'
}

install_service() {
	check_owned_files "$WORK_DIR" "$SCRIPT_FILE" "$ENV_FILE" "$WORK_DIR/manage.sh"
	check_unit
	if [ -f "$ENV_FILE" ]; then read_config; else new_config; fi
	resolve_binary
	check_owned_files "$WORK_DIR/$BINARY" "$KEY_FILE" "$WORK_DIR/server.pub"
	check_config
	prepare_listener
	check_runtime
	check_port
	TEMP_DIR="$(mktemp -d "$WORK_DIR/.slowdns-install.XXXXXX")"
	trap 'rm -rf -- "$TEMP_DIR"' EXIT
	trap 'exit 1' HUP INT TERM
	chmod 0755 "$WORK_DIR/$BINARY"
	write_files
	systemctl enable "$SERVICE"
	systemctl restart "$SERVICE"
	verify_listener
	install_menu_command
	printf 'SlowDNS em execução: %s\nConfiguração: %s\nChave pública: %s/server.pub\n' "$UDP_ADDR" "$ENV_FILE" "$WORK_DIR"
	printf '%s\n' 'Confira o firewall e a delegação DNS antes de conectar pelo HTTP Custom.'
}

uninstall_service() {
	check_unit
	[ -f "$SYSTEMD_DIR/$SERVICE" ] || fail "Esta pasta não tem um serviço SlowDNS instalado"
	systemctl stop "$SERVICE"
	systemctl disable "$SERVICE"
	rm -f "$SYSTEMD_DIR/$SERVICE"
	systemctl daemon-reload
	printf 'Serviço removido. O binário, a configuração e as chaves permanecem em %s\n' "$WORK_DIR"
}

main() {
	local action="${1:-}"
	if [ "$action" = __network ]; then shift; network_hook "$@"; return; fi
	[ "$#" -le 1 ] || fail "Use install ou uninstall. Consulte --help para ver exemplos"
	case "$action" in -h|-help|--help) help; return ;; esac
	check_host
	if [ -z "$action" ]; then
		printf '1. Instalar\n2. Desinstalar\n'
		ask Opção 1 action
	fi
	case "$action" in 1|install) install_service ;; 2|uninstall) uninstall_service ;; *) fail "Escolha Instalar ou Desinstalar" ;; esac
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
