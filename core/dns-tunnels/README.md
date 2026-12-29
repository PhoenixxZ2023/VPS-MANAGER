# Túneis DNS do VPS-MANAGER

O submenu `Conexões e Protocolos > 26` gerencia três implementações independentes de transporte DNS com destino SSH.

## Implementações

| Módulo | Serviço | Transporte no servidor | Destino |
|---|---|---|---|
| VayDNS | `vps-manager-vaydns.service` | UDP/TCP 53 | `127.0.0.1:22` |
| Slipstream | `vps-manager-slipstream.service` | QUIC/UDP 4443 | `127.0.0.1:22` |
| Soar | `vps-manager-soar.service` | UDP 53 | Um único IPv4 público configurado, TCP/22 |

Cada instalação compila uma revisão upstream fixada no script. VayDNS e Soar precisam da porta UDP 53 e são mutuamente exclusivos nesta primeira integração. O instalador não encerra nem modifica outro serviço que já esteja usando a porta. Slipstream usa UDP 4443 e pode coexistir com um dos serviços da porta 53.

## Pré-requisitos

- Linux com systemd, arquitetura compatível com Go e acesso à internet.
- root, `git`, `curl`, `iproute2` (`ss`) e Go instalado.
- O mecanismo Go Toolchain automático pode baixar a versão requerida pelo projeto. VayDNS requer Go 1.27+; Soar requer Go 1.25+.
- OpenSSH ativo e acessível na porta TCP 22.
- Domínio próprio e controle da delegação DNS.

## DNS

VayDNS e Soar precisam de delegação NS para um nameserver cujo registro A aponte ao IPv4 público da VPS. Exemplo ilustrativo:

- A `ns-tun.exemplo.com` → IPv4 público da VPS.
- NS `t.exemplo.com` → `ns-tun.exemplo.com`.

Use um subdomínio dedicado por protocolo; não crie uma segunda delegação concorrente para o mesmo nome. O Slipstream usa o domínio do túnel e o endpoint QUIC UDP/4443; siga a configuração de DNS documentada pelo upstream para o cliente que será utilizado.

## Segurança e limites

- Chaves privadas são armazenadas em `/etc/vps-manager/dns-tunnels/<módulo>/` com permissões restritas e fornecidas ao systemd por credenciais.
- VayDNS e Slipstream encaminham apenas para SSH local.
- Soar upstream permite destinos dinâmicos; por isso o VPS-MANAGER aplica um patch local que restringe o servidor a um único IPv4 público informado na instalação e TCP/22. O binário não aceita destinos privados, outros IPs ou outras portas.
- A chave pública Soar é necessária no cliente. Ela não substitui a autenticação SSH.
- No VPS-MANAGER, Soar passa a ser disponibilizado como módulo definitivo da integração, com revisão upstream fixada e restrição local obrigatória a um único IPv4 público e TCP/22. A maturidade de lançamento do repositório upstream é independente desta integração; valide interoperabilidade, estabilidade e consumo no ambiente de homologação antes da ativação em produção.
- O instalador não abre firewall, não altera DNS do sistema e não interrompe serviços existentes.
- A remoção de um módulo apaga a chave privada daquele módulo. Faça backup seguro se desejar preservar a identidade do servidor.

## Gerenciamento

No menu [02] Conexões e Protocolos, escolha [26] Túneis DNS. O submenu oferece instalação individual, status e gerenciamento por serviço (start, stop, restart, logs, SHA-256 e remoção).

Logs:
```bash
journalctl -u vps-manager-vaydns.service -n 80 --no-pager
journalctl -u vps-manager-slipstream.service -n 80 --no-pager
journalctl -u vps-manager-soar.service -n 80 --no-pager
```

## Referências upstream

- VayDNS: https://github.com/net2share/vaydns
- Slipstream (Go): https://github.com/getlantern/slipstream
- Soar: https://github.com/getlantern/soar
