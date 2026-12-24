#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID == 0 ]] || exit 1
python3 -I -c 'import sys;sys.exit(sys.version_info<(3,9))'
sha256sum -c router.sha256
umask 077
mgr=/usr/local/bin/menussh
if [[ -f $mgr ]] && ! cmp -s "$mgr" menu.sh && [[ $(sha256sum "$mgr"|cut -d' ' -f1) != a7ab67fc016876350882fb6d5d12d10a1b983ff9c0808a90bd9a469b6401d088 ]];then
 echo 'menussh diferente da versão 6.1.1. Use --avulso para preservar o menu local.'
 [[ ${1:-} == --avulso ]] || exit 1
fi
if systemctl is-active -q lumex-router.service;then echo 'Pare o roteador antes de atualizar.';exit 1;fi
mkdir -p /var/backups /usr/local/sbin
backup=$(mktemp -d /var/backups/lumex-router.XXXXXXXX)
echo "Backup em $backup"
for f in "$mgr" /usr/local/sbin/lumex-router /usr/local/lib/lumex-router/router.py /etc/systemd/system/lumex-router.service;do
 if [[ -f $f ]];then cp -p "$f" "$backup/";fi
done
install -d -m755 /etc/lumex-router /usr/local/lib/lumex-router
install -m644 core/router/router.py /usr/local/lib/lumex-router/
install -m700 core/router/gerenciar.sh /usr/local/sbin/lumex-router
install -m644 core/router/lumex-router.service /etc/systemd/system/
[[ -f /etc/lumex-router/draft.json ]] || install -m600 core/router/exemplo.json /etc/lumex-router/draft.json
systemctl daemon-reload
if [[ -f $mgr && ${1:-} != --avulso ]];then
 hash=$(sha256sum core/menu_protocolos.sh|cut -d' ' -f1)
 install -D -m700 core/menu_protocolos.sh "/etc/vps-manager/core/menus/$hash-menu_protocolos.sh"
 install -m755 menu.sh "$mgr"
fi
echo 'Instalado sem ativar. Abra sudo /usr/local/sbin/lumex-router.'
