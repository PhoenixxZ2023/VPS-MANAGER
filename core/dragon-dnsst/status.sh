#!/usr/bin/env bash
if systemctl is-active --quiet dragon-dnsst.service; then
    echo 'DRAGON DNSST · ATIVO (laboratório local)'
elif systemctl is-failed --quiet dragon-dnsst.service; then
    echo 'DRAGON DNSST · FALHA (consulte o serviço dragon-dnsst)'
else
    echo 'DRAGON DNSST · INATIVO (laboratório local)'
fi
echo 'A opção é independente do SlowDNS atual e não abre portas.'
echo 'Ativação requer motor local autorizado e configuração de laboratório.'
if [[ -t 0 ]]; then IFS= read -r -p 'Enter para voltar...' || :; fi
