#!/usr/bin/env bash
# Renderiza configurações de exemplo, sem iniciar serviços.
set -eu
cd "$(dirname "$0")/.."
source core/menu_webpanel_nginx.sh
render() {
    vps_wp_nginx_config "$1" painel.example.org 443 192.0.2.10 8181 /acme /cert /key /identity "$2"
}
dns=$(render domain manual81)
http=$(render domain http80)
acme=$(render acme http80)
ip=$(render ip http80)
[[ $dns == *"listen 81;"* && $dns != *"listen 80;"* ]]
[[ $http == *"listen 80;"* && $http == *"/.well-known/acme-challenge/"* ]]
[[ $acme == *"listen 80;"* && $acme != *"proxy_pass"* ]]
[[ $ip == *"deny all;"* && $ip != *"listen 80;"* ]]
for conf in "$dns" "$http" "$ip"; do
    [[ $conf == *"listen 443 ssl;"* && $conf == *"proxy_pass http://127.0.0.1:8181;"* ]]
    [[ $conf == *"proxy_cookie_path"*"/; Secure"* ]]
done
echo 'Configurações simuladas de domínio, ACME e IP conferidas.'
