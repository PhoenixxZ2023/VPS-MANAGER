#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
cp menu.sh "$dir/"
sed -e "s|^dest=/usr/local/bin/menussh$|dest=$dir/menussh|" -e 's/^\[\[ \$EUID == 0 \]\] ||/true ||/' aplicar.sh >"$dir/check.sh"
grep -Fxq "dest=$dir/menussh" "$dir/check.sh"
cp -- "${1:?Informe o menu original da revisão f51bb06}" "$dir/menussh"
cd "$dir"
cp menussh base
bash check.sh --verificar
bash check.sh
cmp menussh menu.sh
bash check.sh
bash check.sh --restaurar
cmp menussh base
bash check.sh --restaurar
echo '#' >>menu.sh
if bash check.sh;then exit 1;fi
cmp menussh base
echo '#' >>menussh
cp menussh divergente
if bash check.sh;then exit 1;fi
cmp menussh divergente
echo 'Instalação, repetição, restauração e recusas OK'
