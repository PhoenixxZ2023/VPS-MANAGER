#!/usr/bin/env bash
# Executar no checkout local, sem instalar serviços nem consultar as portas reais.
set -eo pipefail
cd -- "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cat >"$tmp/ss" <<'MOCK'
#!/usr/bin/env bash
echo "$1" >>"$COUNT"
case "$CASE" in
    falha) exit 1 ;;
    invalido) echo 'netlink unavailable'; exit 0 ;;
    vazio) exit 0 ;;
    parcial)
        if [[ $1 == -Hltn ]]; then
            printf '%s\n' 'LISTEN 0 128 ::1:22 *:*' 'LISTEN 0 128 [::ffff:127.0.0.1]:80 *:*' \
                'LISTEN 0 128 127.0.0.1:81 *:*' 'LISTEN 0 128 *:81 *:*'
        else
            echo 'UNCONN 0 0 127.0.0.1:domain *:*'
        fi
        exit 0 ;;
    aviso) echo 'Could not open netlink socket' >&2 ;;
esac
case "$1" in
    -Hltn) printf '%s\n' 'LISTEN 0 128 127.0.0.1:22 *:*' 'LISTEN 0 128 [::]:443 [::]:*' 'LISTEN 0 128 [::1]:7300 [::]:*' 'LISTEN 0 128 *:8080 *:*' 'LISTEN 0 128 *:2053 *:*' ;;
    -Hlun) echo 'UNCONN 0 0 127.0.0.53%lo:53 0.0.0.0:*' ;;
    *) exit 1 ;;
esac
MOCK
chmod +x "$tmp/ss"
export PATH="$tmp:$PATH" COUNT="$tmp/count"
for entry in menu.sh update/menu; do
    for sample in falha invalido aviso vazio normal parcial; do
        : >"$COUNT"
        got=$(CASE="$sample" bash "$entry" --resumo-lumex)
        case "$sample" in
            falha|invalido|aviso) want='LX1 tcp22=U tcp80=U tcp81=U tcp443=U tcp2053=U tcp7300=U udp53=U' ;;
            vazio) want='LX1 tcp22=N tcp80=N tcp81=N tcp443=N tcp2053=N tcp7300=N udp53=N' ;;
            parcial) want='LX1 tcp22=L tcp80=L tcp81=S tcp443=N tcp2053=N tcp7300=N udp53=U' ;;
            normal) want='LX1 tcp22=L tcp80=N tcp81=N tcp443=S tcp2053=S tcp7300=L udp53=L' ;;
        esac
        [[ "$got" == "$want" ]] || { echo "Falha em $entry ($sample): $got" >&2; exit 1; }
        [[ $(wc -l <"$COUNT") == 2 ]] || { echo 'Esperadas duas consultas.' >&2; exit 1; }
    done
    expected=$(awk '$2=="menu_theme.sh" && length($1)==64 {print $1}' "$entry")
    printf '%s  core/menu_theme.sh\n' "$expected" | sha256sum -c -
done
source core/menu_theme.sh
vmt_init(){ VMT_THEME=$theme; VMT_COLS=$width; }
vmt_header(){ :; }
vps_ssh_online_summary(){ :; }
SYS_LANG=pt
M_OPT99=DESINSTALAR M_OPT0=SAIR M_OPT5=PAINEL M_OPT6=ATUALIZAR M_OPT8=FERRAMENTAS
for theme in classico grade; do
    for width in 44 100; do
        vmt_main_view >"$tmp/menu" 2>"$tmp/errors"
        [[ ! -s "$tmp/errors" ]] || { cat "$tmp/errors" >&2; exit 1; }
        sed -E $'s/\033\\[[0-9;]*m//g' "$tmp/menu" >"$tmp/plain"
        [[ $(grep -oF '[00]' "$tmp/plain" | wc -l) == 1 ]]
        grep -Fq '[09] . CHECKUSER LUMEX' "$tmp/plain"
        grep -Fq '[10] . BOT OFICIAL DO TELEGRAM' "$tmp/plain"
        grep -Fq '[99] . DESINSTALAR' "$tmp/plain"
    done
done
echo 'LX1, integridade do tema, CheckUser, Telegram e saída OK'
