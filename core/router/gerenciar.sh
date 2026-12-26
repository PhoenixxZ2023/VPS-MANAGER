#!/bin/bash
set -uo pipefail
[[ $EUID == 0 ]] || exit 1
umask 077
cd /etc/lumex-router || exit 1
unit=lumex-router.service
router(){ /usr/bin/python3 -I /usr/local/lib/lumex-router/router.py "$@"; }
apply_lumex_routes(){
 local src=$1 was=0
 router validate "$src" || return 1
 if systemctl is-active -q "$unit";then was=1;fi
 echo "A aplicação pode interromper as conexões deste roteador."
 read -rp "Aplicar? [s/N] " ok
 [[ $ok == s || $ok == S ]] || return 0
 install -m 644 "$src" next.json || return 1
 if [[ -f active.json ]];then cp -p active.json previous.json || return 1;fi
 if ((was));then systemctl stop "$unit" || return 1;fi
 if router check next.json && mv -f next.json active.json && systemctl restart "$unit" && sleep 2 && systemctl is-active -q "$unit";then
  systemctl enable "$unit" && echo 'Roteador ativo. Confira o relatório.'
  return
 fi
 echo 'Falha. Restaurando estado anterior.'
 systemctl stop "$unit"
 if [[ -f previous.json ]];then cp -p previous.json active.json;else rm -f active.json;fi
 if ((was));then systemctl start "$unit";fi
 return 1
}
export_vps(){
 python3 -I - <<'PY'
import subprocess,json,secrets,os
from pathlib import Path
pub=Path('/etc/ssh/ssh_host_ed25519_key.pub')
fp=subprocess.check_output(['ssh-keygen','-lf',str(pub)],text=True).split()[1]
with open('/dev/tty') as tty:
 def ask(prompt):
  print(prompt,flush=True);return tty.readline().strip()
 host=ask('IP ou domínio público da VPS')
 port=int(ask('Porta SSH [22]') or 22)
assert host and 0<port<65536
v=dict(id=secrets.token_hex(8),host=host,name=host[:60],port=port,priority=1,pool='principal',active=False,udp=0,fingerprint=fp)
Path('vps.json').write_text(json.dumps(dict(format='lumex-vps-1',vps=[v]),indent=2))
print('/etc/lumex-router/vps.json • Confira a chave ED25519 no painel antes de ativar.')
PY
}
while true; do
 if declare -F vmt_submenu_open >/dev/null; then
  if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then printf '\e[H\e[2J'; fi
  vmt_init
  vmt_submenu_open
  vmt_submenu_title 'LUMEX • PORTAS E DNS'
  vmt_main_options 1 'EDITAR ROTAS' 2 'SIMULAR' 3 'APLICAR' 4 'DIAGNÓSTICO' \
   5 'REINICIAR' 6 'PARAR E DESABILITAR' 7 'RESTAURAR BACKUP' 8 'EXPORTAR VPS SSH' \
   9 'REGISTROS' 0 'VOLTAR'
  vmt_prompt
  IFS= read -r n || break
  vmt_after_box_input
 else
 printf '\033[1;36m\nLUMEX • PORTAS E DNS\n[01] EDITAR ROTAS      [02] SIMULAR\n[03] APLICAR           [04] DIAGNÓSTICO\n[05] REINICIAR         [06] PARAR E DESABILITAR\n[07] RESTAURAR BACKUP  [08] EXPORTAR VPS SSH\n[09] REGISTROS         [00] VOLTAR\033[0m\n'
 read -rp 'Opção: ' n || break
 fi
 case "$n" in
  1|01) if command -v nano >/dev/null;then nano draft.json;else vi draft.json;fi ;;
  2|02) router check draft.json;router report draft.json ;;
  3|03) apply_lumex_routes draft.json ;;
  4|04) systemctl is-active "$unit";f=active.json;[[ -f $f ]] || f=draft.json;router report "$f" |tee report.json;echo /etc/lumex-router/report.json ;;
  5|05) systemctl restart "$unit" ;;
  6|06) systemctl disable --now "$unit" ;;
  7|07) [[ -f previous.json ]] && apply_lumex_routes previous.json || echo 'Restauração indisponível ou falhou.' ;;
  8|08) export_vps ;;
  9|09) journalctl -u "$unit" -n 40 --no-pager ;;
  0|00) break ;;
 esac
 if declare -F vmt_submenu_open >/dev/null && [[ -t 0 ]]; then
  IFS= read -r -p "Enter para voltar..." || break
 fi
done
