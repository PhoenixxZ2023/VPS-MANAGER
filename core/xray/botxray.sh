#!/bin/bash
# Compatibilidade com chamadas antigas ao gerenciador Telegram.
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/botvpsmanager.sh" "$@"
