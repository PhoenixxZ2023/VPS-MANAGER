# BTUN completo 1.0.44 (opção 21)

Não substitui a opção 18 (BHTTP v2 para SSH) nem altera HCR, Nginx,
HAProxy, SSH, UFW ou as configurações do Painel LumeX. O app e o painel já
usam os perfis SSH BHTTP, SSH_XHTTP e LXTUNNEL (DTPROTO).

## Instalar

1. Use Linux AMD64 ou ARM64 com systemd, glibc 2.34+ (Ubuntu 22.04+),
   `libpam0g`, `curl`, `iproute2` e `openssl`. Os modos DTPROTO
   também precisam de `python3`, `nftables`, `/dev/net/tun` e
   roteamento IPv4 já ativo no host.
2. Entre em **menussh → 6. Atualizar script**, depois **2 → 21 → 1**
   para instalar ou atualizar os três binários. A opção detecta a arquitetura,
   baixa os arquivos soltos de `core/btun-stack/bin/` e verifica cada
   SHA-256 contra o manifesto e contra a versão fixada no instalador.
   Não precisa de ZIP, FTP, compilador, Go ou cabeçalhos do PAM na VPS.
3. Se já tiver instalado pela versão antiga, pare apenas os serviços da
   opção 21 antes de atualizar. As unidades, portas e perfis permanecem.
   Use **2** para configurar a porta de cada perfil, **3** para iniciar,
   **4** para parar, **5/6** para status/logs e **8** para desinstalar
   o conjunto com confirmação. Não há início automático. Pare o serviço
   antes de reconfigurar. Portas já em uso ou reservadas não são tomadas.
4. No painel, aponte o perfil para a VPS e a porta do listener escolhido.
   Nos modos SSH, use o fingerprint da chave do OpenSSH. Nos modos XHTTP,
   use no app o nome coberto pelo certificado e a porta do listener TLS.

| Perfil do menu | Porta sugerida | Encaminhamento e escuta |
| --- | ---: | --- |
| BHTTP para SSH | 17080 | SSH local, porta configurável; início público com confirmação |
| SSH_XHTTP | 17443 | SSH local; TLS obrigatório, listener dedicado |
| DTPROTO TCP | 17300 | Núcleo BTUN; somente loopback |
| LXPROTO BHTTP | 80 | Núcleo BTUN; local por padrão, rede com confirmação |
| LXPROTO XHTTP | 17444 | Núcleo BTUN; TLS obrigatório, listener dedicado |

Para o LXPROTO BHTTP pela rede, pare o perfil se já estiver ativo e
use **2 → 4**, confirme a porta (padrão 80) e escolha **s** no aviso de acesso
externo. Depois use **3 → 4** e confirme o início público. No Painel LumeX,
escolha **LXTUNNEL · BHTTP**, IP ou domínio da VPS e a mesma porta. Não use
a porta interna 17300 no app. Instalações e perfis existentes não passam de
local para rede automaticamente; escolha **N** e reconfigure para voltar a
usar somente `127.0.0.1`.

O BHTTP externo aceita origens de qualquer IP que o firewall permita e
continua exigindo autenticação PAM. Ele não adiciona TLS. Prefira uma rede
confiável ou uma camada de proteção adicional. O menu não abre portas
no firewall do sistema ou do provedor. Para acesso externo com TLS integrado,
há também LXPROTO XHTTP com certificado válido; é um perfil diferente.
O núcleo inicializa `vpsbtun21` com `10.89.77.0/24` e PAM local para contas
com UID ≥ 1000. Os listeners BHTTP/XHTTP rodam sem root; a interface e o PAM
são geridos pelo núcleo. O roteamento registra uma tabela nftables própria,
remove só essa tabela ao parar o núcleo e não muda políticas de outras
redes nem o sysctl. Um firewall existente que bloqueie encaminhamento
pode precisar de regra própria para a interface. Para liberar a interface e
as rotas ao encerrar o teste, pare primeiro os perfis LXPROTO BHTTP e LXPROTO XHTTP, depois DTPROTO TCP.

Os binários foram gerados do pacote BTUN 1.0.44 entregue pelo mantenedor.
BHTTP e XHTTP são binários Go estáticos; o núcleo usa PAM do sistema.
