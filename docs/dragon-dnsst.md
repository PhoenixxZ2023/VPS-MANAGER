# DRAGON DNSST (LAB)

Proposta de integração independente do SlowDNS, FAST DNS e New-Slow. Este
repositório **não fornece, baixa nem redistribui o motor Vereda**. O submenu
[26] consulta o estado; não instala nem ativa um serviço.

## Contrato de laboratório

- Motor local autorizado e conferido por SHA-256. Usa modo DNSTT padrão
  (TXT), sem servidor SOCKS, e encaminha somente para OpenSSH no loopback.
- O serviço de laboratório escuta apenas em 127.0.0.1, UDP alto (55353 por
  padrão), com usuário dinâmico. Não altera firewall, DNS, Nginx ou serviços
  existentes. O perfil não é utilizável em uma rede externa nesta fase.
- São distintas a chave pública DNSTT e a impressão SHA-256 da chave de
  host OpenSSH. Senha SSH, chave privada e credenciais do operador não
  entram em arquivos do painel.
- Para testes em um ambiente separado, o administrador fornece o executável
  compatível em /usr/local/libexec/dragon-dnsst/dnstt-server e o SHA-256
  aprovado (uma linha hexadecimal) em /etc/dragon-dnsst/engine.sha256.
  O arquivo /etc/dragon-dnsst/server.env aceita DRAGON_DOMAIN (obrigatório),
  DRAGON_PORT (opcional) e DRAGON_SSH_PORT (opcional) e a chave privada fica
  em /etc/dragon-dnsst/server.key com acesso exclusivo do administrador.
  A unidade lê a chave via credencial do systemd. Não é um instalador.
- O app/painel precisam reconhecer o modo DRAGON_DNSST antes de publicar
  perfis. Liberação só após validar motor, licença, aparelho e rollback.
