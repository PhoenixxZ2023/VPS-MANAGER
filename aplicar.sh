#!/usr/bin/env bash
set -euo pipefail
umask 077
cd -- "$(dirname -- "$0")"
dest=/usr/local/bin/menussh
backup="$dest.bak.lumex723"
base=d35fe0dd939e3984c922a9a2c15f2e9bf5e95f4e4c575b35b5f3e59611b0437f
novo=9036b8eaa008fbde9431657f3d2aa52fb2bb93209b217272e2028b02d2d886bc
falhar(){ echo "$*" >&2; exit 1; }
conferir(){ [[ -f $1 && ! -L $1 ]] && printf '%s  %s\n' "$2" "$1" | sha256sum --strict --status -c -; }
[[ $# -le 1 ]] || falhar 'Use aplicar.sh [--verificar|--restaurar]'
modo=${1:---aplicar}
case "$modo" in --aplicar|--restaurar|--verificar) ;; *) falhar 'Opção desconhecida';; esac
if [[ $modo == --verificar ]]; then
    conferir menu.sh "$novo" || falhar 'Pacote inválido'
    if conferir "$dest" "$novo";then echo 'Diagnóstico instalado'
    elif conferir "$dest" "$base";then echo 'Menu compatível'
    else falhar 'Revisão não compatível';fi
    exit 0
fi
[[ $EUID == 0 ]] || falhar 'Execute como root.'
exec 9>"$dest.lumex.lock"
flock -n 9 || falhar 'Outra atualização está em andamento.'
origem=menu.sh;antes=$base;depois=$novo
if [[ $modo == --restaurar ]];then origem=$backup;antes=$novo;depois=$base;fi
if conferir "$dest" "$depois";then echo 'O menu já está na versão solicitada.';exit 0;fi
conferir "$dest" "$antes" || falhar 'A versão instalada difere. Menu preservado.'
conferir "$origem" "$depois" || falhar 'Arquivo de origem ausente ou diferente. Menu preservado.'
tmp=$(mktemp "$dest.tmp.XXXXXX")
copia=''
trap 'rm -f -- "$tmp"; if [[ -n $copia ]];then rm -f -- "$copia";fi' EXIT
cp -p -- "$dest" "$tmp"
cat -- "$origem" >"$tmp"
conferir "$tmp" "$depois" || falhar 'Falha ao preparar menu.'
bash -n "$tmp"
if [[ $modo == --aplicar ]];then
    if [[ ! -e $backup && ! -L $backup ]];then
        copia=$(mktemp "$dest.old.XXXXXX")
        cp -p -- "$dest" "$copia"
        conferir "$copia" "$base" || falhar 'Backup inconsistente.'
        ln -T -- "$copia" "$backup"
    fi
    conferir "$backup" "$base" || falhar 'Backup anterior divergente. Menu preservado.'
fi
conferir "$dest" "$antes" || falhar 'Menu alterado simultaneamente.'
mv -fT -- "$tmp" "$dest"
echo "Menu atualizado. Backup em $backup"
