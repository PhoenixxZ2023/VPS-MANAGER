#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID == 0 ]] || { echo 'Execute como root.'; exit 1; }
sha256sum -c checkuser-v2.sha256
python3 -B core/checkuser-v2/test_api.py
mgr=/usr/local/bin/menussh
if [[ -f $mgr && ${1:-} != --avulso ]] && ! cmp -s "$mgr" menu.sh; then
  [[ $(sha256sum "$mgr"|cut -d' ' -f1) == 7312ae30ca3573aff541cc2ab60f5ecea38e635ded0f752f7d930c7b84c2bfcd ]] || {
    echo 'Menu diferente da 6.2.0. Use --avulso para preservar o menu atual.';exit 1; }
fi
getent group lumex-cu2 >/dev/null || groupadd --system lumex-cu2
id lumex-cu2 >/dev/null 2>&1 || useradd --system -g lumex-cu2 --no-create-home --shell /usr/sbin/nologin lumex-cu2
install -d -m750 -o root -g lumex-cu2 /etc/lumex-checkuser-v2
install -m755 core/checkuser-v2/account.py /usr/local/sbin/lumex-checkuser-v2
install -m644 core/checkuser-v2/lumex-checkuser-v2.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable lumex-checkuser-v2
systemctl restart lumex-checkuser-v2
sleep 1
systemctl is-active --quiet lumex-checkuser-v2
if [[ -f $mgr && ${1:-} != --avulso ]] && ! cmp -s "$mgr" menu.sh;then
  mkdir -p /var/backups
  backup=$(mktemp /var/backups/menussh-620.XXXXXXXX)
  cp -p "$mgr" "$backup"
  echo "Backup do menu em $backup"
  file=core/menu_lumex_checkuser.sh
  hash=$(sha256sum "$file"|cut -d' ' -f1)
  install -D -m700 "$file" "/etc/vps-manager/core/menus/$hash-menu_lumex_checkuser.sh"
  install -m755 menu.sh "$mgr"
fi
echo 'API em 127.0.0.1 porta 18444. Configure o HTTPS seguindo o LEIA-ME.'
