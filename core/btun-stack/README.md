# BTUN completo 1.0.44 (opção 21)

Não substitui a opção 18 (BHTTP v2 para SSH) nem altera HCR, Nginx,
HAProxy, SSH, UFW ou as configurações do Painel LumeX. O app e o painel já
usam os perfis SSH BHTTP, SSH_XHTTP e LXTUNNEL (DTPROTO).

## Instalar

1. Use Debian/Ubuntu Linux AMD64 ou ARM64, Go 1.21 ou posterior, `build-essential`,
   `libpam0g-dev`, `python3`, `iproute2`, `openssl` e systemd.
   Os modos DTPROTO também precisam de `nftables`, `/dev/net/tun` e
   roteamento IPv4 já ativo no host.
2. Copie para a VPS o pacote **BTUN-1.0.44-servidor-source.zip** fornecido
   separadamente ao mantenedor (o ZIP original **BTUN-v1.0.44-app-server-source.zip**
   também é aceito). Se o pequeno pacote estiver em `/root`, basta Enter na opção 1.
   O instalador confere SHA256, extrai só o fonte Go e compila os três binários
   para a arquitetura da VPS. Não executa scripts do ZIP nem acessa o proxy Go.
3. Entre em **menussh → 2 → 21 → 1** para preparar os binários.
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
| DTPROTO BHTTP | 17081 | Núcleo BTUN; somente loopback |
| DTPROTO XHTTP | 17444 | Núcleo BTUN; TLS obrigatório, listener dedicado |

DTPROTO sem TLS fica em `127.0.0.1`: não exponha diretamente essas
portas em redes não confiáveis. Para acesso externo DTPROTO, use XHTTP com TLS
e certificado válido. Não use os endereços de exemplo do pacote original.
O núcleo inicializa `vpsbtun21` com `10.89.77.0/24` e PAM local para contas
com UID ≥ 1000. Os listeners BHTTP/XHTTP rodam sem root; a interface e o PAM
são geridos pelo núcleo. O roteamento registra uma tabela nftables própria,
remove só essa tabela ao parar o núcleo e não muda políticas de outras
redes nem o sysctl. Um firewall existente que bloqueie encaminhamento
pode precisar de regra própria para a interface. Para liberar a interface e
as rotas ao encerrar o teste, pare primeiro DTPROTO BHTTP/XHTTP, depois TCP.
