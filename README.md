# VPS-MANAGER

Painel de terminal para administrar contas SSH, conexões Xray e serviços de túnel em uma VPS Linux. Esta edição reúne o Core Manager do XRAY2026, o bot do Telegram, HCR v1 e v2, BHTTP DTunnel, TURBOProxy-VPN e TURBO MULTIPROXY. O comando de acesso ao painel é `menussh`.

## LumeX 6.3.0 oficial • CheckUser 2.0

No menu `menussh` → 09, use 01 para SSH, 03 para LXPROTO BHTTP/XHTTP e 04 para contas vinculadas. A API de códigos é opcional.

## Sessão autenticada

Em menussh → 09 configure o CheckUser SSH existente. O app usa o subsistema lumex-checkuser-v1 na sessão SSH. Contas sem esse subsistema ou sem limite reconhecido podem ficar sem resposta. A API de códigos é opcional.

- Modos mantidos — SSH_DIRECT, SSH_BHTTP, SSH_HCR2, SSH_HCR_GAME, SSH_HCR_FORJADO.
- Habilitados na 6.3.0 — SSH_PROXY, SSL_DIRECT, SSL_PROXY, SSH_BHTTP2, SSH_XHTTP, DNSTT, SLIPSTREAM, VAYDNS, SOAR e MASTERDNS em SSH. O transporte precisa concluir a autenticação SSH. A consulta não corrige falhas de rede ou login.
- DTPROTO_BHTTP e DTPROTO_XHTTP continuam em /v1/checkuser com a prova da sessão LXPROTO. Minha conta reapresenta os dados do início daquela sessão. Desmarcar abertura automática oculta o aviso inicial, mas a prova continua sendo usada no login. Para SSH, a consulta manual busca os dados novamente.

## Consulta independente por código

Disponível para DTPROTO_TCP, V2RAY, VLESS, VMESS, TROJAN, SHADOWSOCKS, WIREGUARD, HYSTERIA1, HYSTERIA2, UDP_CUSTOM, OVPN_PROXY, OVPN_SSL, OVPN_TCP, OVPN_UDP, OVPN_WS, OVPN_WSS e MASTERDNS_SOCKS5.

O administrador cadastra os dados separadamente. A API consulta o registro indicado pelo código, modo e ID do perfil. Não verifica a identidade no motor VPN, não sincroniza usuários, não encerra sessões e não impõe limites. Quem possui o código e conhece o perfil pode consultar aquele cadastro até revogação ou substituição. Vencimento é informativo. Não compartilhe códigos entre clientes.

1. Em Linux com Python 3.9+ e systemd, abra `menussh` → 09 → 04. A primeira abertura baixa, verifica e ativa a API em 127.0.0.1 na porta 18444. Os cadastros ficam em /etc/lumex-checkuser-v2/accounts.json. A opção volta a ativar o serviço se estiver parado.
2. Para publicar as duas APIs usando o certificado do painel, veja HTTPS automático abaixo. Para servidores com proxy próprio, integre manualmente core/checkuser-v2/nginx.conf no bloco HTTPS existente.
3. Em `menussh` → 09 → 04 → 01 selecione o número do protocolo (01 a 17), ou use os comandos abaixo. Substitua o ID pelo ID real do perfil. A data é o primeiro dia vencido em UTC. Data, limite e plano são opcionais.

```bash
sudo /usr/local/sbin/lumex-checkuser-v2 emitir VLESS vps-1 cliente01 --vence 2027-06-01 --limite 2 --plano Mensal
sudo /usr/local/sbin/lumex-checkuser-v2 listar
```

Entregue o código em canal privado. O app solicita o código a cada consulta e não grava o valor. O serviço armazena apenas o hash do código. Reemitir para o mesmo modo, perfil e usuário invalida o anterior. Para revogar o exemplo use `sudo /usr/local/sbin/lumex-checkuser-v2 revogar VLESS/vps-1/cliente01`.

### HTTPS automático das duas APIs

Atualize em `menussh` → 06 e abra **09 → 05** com as duas APIs locais ativas. A opção aplica a configuração da porta TCP 2053. Ela requer o site Nginx padrão /etc/nginx/sites-enabled/lumex-panel-https com um domínio, certificado válido e resposta 204 em /readyz na 443. Preserva o site original e recusa configurações externas na porta 2053.

O arquivo gerenciado é /etc/nginx/conf.d/lumex-checkuser-2053.conf. O instalador valida o Nginx, recarrega o serviço e testa localmente as duas rotas HTTPS sem credenciais. Espera 401 em /v1/checkuser e 403 em /v2/account. Se a validação falhar, restaura o arquivo anterior. Repita a opção 05 ao trocar o domínio ou o caminho do certificado.

Cadastre as duas URLs exibidas nos campos correspondentes do Painel LumeX. A validação local não cobre DNS público, firewall, proxy externo nem regras do provedor. Mantenha 18443 e 18444 em loopback. Para retirar o HTTPS gerenciado, mova o arquivo gerado para fora de conf.d e execute `nginx -t && systemctl reload nginx`. Isso remove o acesso externo às duas rotas.

Para retirar a API, remova o endereço no painel e o trecho do Nginx, valide e recarregue. Execute `sudo systemctl disable --now lumex-checkuser-v2`. Se o menu foi atualizado, restaure o backup informado pelo instalador. O cadastro permanece no disco.

## Portas e DNS

Abra `menussh` → 02 → 25. No primeiro acesso confirme a instalação opcional dos arquivos verificados por SHA-256. É necessário Python 3.9+ com systemd. Para instalar a partir da pasta completa, use `sudo bash instalar-roteador.sh --avulso` e abra `sudo /usr/local/sbin/lumex-router`.

A instalação deixa o roteador desligado. Em 01 edite as rotas. O exemplo escuta em loopback e usa portas de teste. Em 02 simule e confira os conflitos. Em 03 confirme a aplicação somente após configurar serviços locais autenticados. O roteador usa Host HTTP, SNI TLS ou zona DNS. O HTTPS é repassado ao destino sem encerrar o TLS. A entrada DNS aceita UDP e TCP e o destino recebe UDP. Não exponha interfaces administrativas nem use o nome solicitado pelo cliente como autenticação.

A opção 04 salva o diagnóstico em /etc/lumex-router/report.json. A 08 exporta a VPS SSH inativa e sem senha em /etc/lumex-router/vps.json. Abra esses arquivos em Servidores VPS no Painel LumeX. Para interromper e desabilitar o roteador, use 06. Para restaurar a configuração anterior, use 07.

## MasterDNS LumeX

Abra `menussh` → 02 → 24. No primeiro acesso, o menu baixa o módulo e verifica o SHA-256 antes de instalar. Requer Linux amd64 ou arm64, Python 3.8+ e systemd 247+. Selecione 01 para SSH ou 02 para SOCKS5. A opção 03 mostra os dados do aplicativo. Há uma instância por VPS. Trocar o modo exige confirmação e troca a chave.

Confira a delegação NS e a disponibilidade da porta UDP 53. Não desligue o resolvedor do sistema para liberar a porta. Compartilhe a chave somente por canal privado. SOCKS5 não vincula o acesso a contas SSH individuais. Os binários usam MasterDnsVPN de Masterking32, revisão 4144e544d220681a8e8fe808855ac09dcd07c31c com ajustes LumeX. Consulte [a licença](core/masterdns/LICENSE-MasterDnsVPN).

## Instalação na VPS

Use uma VPS nova baseada em Debian ou Ubuntu, com Bash, apt, systemd e acesso à internet. Entre como root e execute o mesmo instalador com **um** dos comandos abaixo no terminal da VPS. Os componentes são baixados diretamente do repositório.

**Com wget**

```bash
wget -O install.sh https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/install.sh && bash install.sh
```

**Com curl (no Bash)**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/install.sh)
```

Após a instalação, para abrir o painel em uma nova sessão administrativa, digite:

```bash
menussh
```

## Painel web local e firewall

O painel web do **VPS-MANAGER** (não o Painel LumeX) agora escuta apenas em
`127.0.0.1`. Para uma instalação nova, use `menussh → 5 → 1`. Para migrar
um painel existente, use `menussh → 6` e depois `5 → 5`. A migração pede
confirmação, preserva o hash válido da senha, invalida sessões antigas e não
abre portas. Acesse do computador por túnel SSH, substituindo usuário, IP e
porta local se necessário:

```bash
ssh -N -L 8181:127.0.0.1:8181 USUARIO@IP_DA_VPS
```

Abra `http://127.0.0.1:8181` no navegador. Acesso direto por IP público não
faz parte dessa configuração. Se a migração falhar após parar o serviço,
restaura os arquivos anteriores sem reabrir o painel legado ao público.
Regras antigas de firewall não são apagadas automaticamente.

Em `menussh → 8 → 6` o firewall permite uma porta TCP/UDP por vez, de uma
origem explícita, com confirmação e somente se o UFW já estiver ativo.
O menu não ativa o UFW, não limpa regras existentes e não muda as políticas
padrão. O bloqueio de torrents é opcional, e a opção 3 só consulta regras.

## SlowDNS / DNSTT para OpenSSH

Em **02 → 05 · SLOWDNS / DNSTT**, use **01 Preparar**, **02 Iniciar** e
**04 Ver dados do perfil**. O módulo compila a
[versão oficial DNSTT 20260501](https://www.bamsoftware.com/software/dnstt/),
confere o SHA-256 do código-fonte e usa Go 1.21 ou superior. Se necessário,
baixa temporariamente o compilador Go verificado em Linux AMD64 ou ARM64.
Requer curl, unzip, tar, iproute2, util-linux e systemd com `LoadCredential`
(Ubuntu 22.04 ou posterior). O OpenSSH fica em `127.0.0.1:22`.

O módulo recusa uma porta UDP 53 ocupada sem parar outros serviços. Se
apenas o resolvedor local usa um endereço de loopback, informe o IPv4
atribuído à interface da VPS em vez de `0.0.0.0`. Em redes com NAT, esse
IPv4 pode ser diferente do IP público. A regra de entrada UDP 53 deve ser
administrada no firewall da VPS e no provedor. O instalador não toca no
firewall nem habilita o serviço no boot.

O serviço novo `vps-manager-slowdns.service` não substitui o legado
`vps-slowdns.service` nem o **[22] FAST DNS**. Não rode dois servidores
no mesmo IP/porta. Configure o cliente com a chave pública mostrada em
**04** e com o domínio delegado. O login continua sendo o do OpenSSH.

## Guia do menu

A opção **2** do menu principal abre o gerenciador de instalações e protocolos.

| Caminho | Recurso | Uso |
|---|---|---|
| 2 → 1 | Core Manager do XRAY2026 | Configurar Xray e os transportes para os perfis VLESS. |
| 2 → 3 | HCR | Selecionar HCR v1 ou v2. |
| 2 → 6 → 1 ou 2 | BHTTP v1 ou v2 | Acessar as versões anteriores do BHTTP. |
| 2 → 6 → 3 | BHTTP DTunnel | Ativar o servidor BHTTP com encaminhamento ao SSH local. |
| 2 → 6 → 4 | TURBOProxy-VPN | Instalar o motor BHTTP 2.4.1 e escolher as portas de entrada e do SSH local. |
| 2 → 16 | TURBO MULTIPROXY | Compartilhar uma porta pública entre HCR, BHTTP, WebSocket, XHTTP e SSH_XHTTP. |
| 2 → 17 | HAProxy + Xray | Administrar o encaminhamento avançado e consultar as rotas. |
| 2 → 18 | BHTTP v2 nativo (BTUN) | Instalar e gerenciar o servidor compatível com o perfil SSH BHTTP v2 do LumeX. |
| 2 → 27 | LXProto (Payload/SSL/BHTTP) | Instalar/atualizar da release oficial PhoenixxZ2023/LXProto (SHA-256 verificado), iniciar/parar/reiniciar, status/logs e remover. Payload 80, SSL 443, BHTTP 7080. |

## Contas SSH, Xray e Telegram

Ao criar uma conta SSH, informe nome, senha, validade em dias e limite de conexões. Com Xray habilitado, o painel permite criar também o acesso Xray e apresenta o UUID no resumo. O limite informado nesse fluxo se aplica ao SSH. Serviços HCR e BHTTP que encaminham ao SSH local usam a conta SSH da VPS. Um destino HCR remoto usa as credenciais desse destino.

Para configurar Xray e o bot:

1. Em **Ferramentas e Sistema → Gestor de Domínio**, informe o domínio que aponta para a VPS.
2. Abra **2 → 1 → Instalar/Configurar** e configure o transporte desejado, como WebSocket, gRPC ou XHTTP.
3. Em **Menu principal → 10. Bot Oficial do Telegram → 1. Instalar ou atualizar bot**, informe o token do BotFather e o ID numérico do administrador ou mantenha os dados existentes. Se o serviço legado estiver habilitado, o instalador pede confirmação antes de substituí-lo. A configuração antiga permanece no servidor; os revendedores do bot antigo não ganham acesso automático ao bot oficial.
4. Em uma conversa privada, toque em **Iniciar** (ou envie `/start` uma vez). Use os botões **Criar usuário SSH** e **Criar usuário Xray**. Cada fluxo cria somente a conta escolhida. As demais opções, como renovação e backup de Xray, também são clicáveis.

O bot oficial reutiliza a implementação do XRAY2026 adaptada ao VPS-MANAGER (`botvpsmanager.sh` e `botvpsmanager.py`). Em instalações existentes, execute **6. Atualizar Script** antes de abrir o menu do bot. Atualizar o script baixa os módulos; só a ação **Instalar ou atualizar bot** altera o serviço do Telegram. O atalho em **Ferramentas e Sistema → 3** também continua disponível.

## Acesso HTTPS ao Painel Web SSH pelo Nginx (sem Cloudflare Tunnel)

Com o painel HTTP local iniciado, abra **[05] Gerenciar Painel Web → [08] HTTPS com Nginx**. Em Debian/Ubuntu, o assistente pode instalar o Nginx após confirmação, ou usar a instalação existente. Ele só cria um site dedicado em `/etc/nginx/conf.d/`, testa a configuração e mantém a escuta do painel em `127.0.0.1`. Não modifica os sites/certificados do LumeX nem abre portas no firewall. O modo por domínio pede só o endereço e a porta HTTPS e aceita acesso de qualquer rede com o login original do painel. O modo por IP continua restrito ao IPv4 autorizado.

- **[01] IP com HTTPS restrito:** sugere a porta externa `9443`. Usa certificado autoassinado exclusivo para o IPv4 informado. Importe/confie na cópia do certificado público obtida pelo seu SSH antes de acessar; não ignore alertas de certificado. Não é preciso cadastrar domínio nem usar Cloudflare.
- **[02] Domínio com HTTPS (qualquer rede):** sugere `443` e permite escolher outra porta HTTPS de `1024` a `65535`, diferente da porta HTTP local. Usa um certificado público do Let’s Encrypt e limita tentativas de login por IP, sem exigir autorização prévia de rede. Se o painel instalado for antigo, o assistente atualiza somente o aplicativo do Painel Web SSH, preservando as credenciais. Ao escolher porta alternativa, acesse `https://subdominio:porta` e confira as regras de entrada dessa porta; o script não as modifica. Para este modo direto, o DNS deve apontar ao IPv4 da VPS (registro `A` **Somente DNS**, sem proxy e sem outros endereços). A porta `80` precisa chegar ao Nginx para a validação e renovação do certificado; nela o site serve apenas os arquivos de desafio. A `443` é compartilhada por domínio, desde que pertença ao Nginx. As demais rotas, incluindo as do LumeX, ficam como estavam. Não altere a configuração de outros domínios no Cloudflare.

Se a porta necessária pertence a outro serviço ou a configuração entra em conflito, pare e revise em vez de desligar o outro serviço. Para fechar um teste, retire apenas o site dedicado e valide/recarregue o Nginx. O HTTPS com Tunnel continua disponível separadamente.

## HTTPS de origem para o Painel Web SSH

Depois de instalar e testar o painel local, acesse **menu principal → 05. Gerenciar Painel Web → 06. Configurar domínio HTTPS (Local)**. No Ubuntu/Debian, essa opção usa o pacote `stunnel4` e o OpenSSL. Informe o subdomínio (sem `https://`) e escolha uma porta TLS local diferente da HTTP (padrão `8444`). Ela cria uma chave exclusiva e um certificado de origem autoassinado com validade de 365 dias. A opção **07** mostra o domínio, a validade e testa a origem com verificação do certificado.

O serviço HTTPS escuta só em `127.0.0.1`, encaminhando para o painel existente. Ele não altera Nginx, o Painel LumeX, o certificado do LumeX, portas públicas, DNS ou firewall. Não altere a porta HTTP local sem ajustar também o destino TLS em `stunnel.conf`.

Para acesso pelo navegador, configure uma aplicação **Cloudflare Access** para o subdomínio com um grupo restrito e, depois, a rota de um **Cloudflare Tunnel** no mesmo servidor. Use a origem `https://127.0.0.1:8444` (ou a porta escolhida), **Origin Server Name** com o subdomínio e **CA Pool** apontando para `/etc/vps-manager/webpanel-tls/server.crt`. Mantenha a validação TLS habilitada e ative **Protect with Access** antes de publicar. Não exponha a porta local nem troque o certificado público do Cloudflare pelo certificado de origem. Se precisar interromper esse teste, desative a rota e pare só `vps-webpanel-tls.service`.

## HCR e BHTTP em portas diretas

Para testar HCR v2 no HTTP Custom, abra **2 → 3 → 2**, configure o serviço e informe a porta pública no aplicativo. Para compartilhar a porta com o TURBO MULTIPROXY, configure o HCR v2 em modo plain em uma porta local separada e informe essa porta no menu **2 → 16**. O binário v2 incluído é Linux x86-64.

Para BHTTP, abra **2 → 6 → 3** (DTunnel) ou **2 → 6 → 4** (TURBOProxy-VPN). Informe separadamente a porta pública BHTTP e a porta local do SSH. Por exemplo, se o BHTTP escuta na 8080 e o SSH na 22, o cliente BHTTP deve usar a **8080**. O pacote TURBOProxy-VPN inclui binários para Linux AMD64 e ARM64.

### BHTTP v2 nativo (BTUN)

Em uma instalação existente, use **6. Atualizar Script** no `menussh`. Depois abra **2 → 18** e selecione **1. Instalar / atualizar**. Não é preciso reinstalar o VPS-MANAGER ou o LumeX. Quando pedir o ZIP, pressione **Enter** para baixar automaticamente o pacote do próprio repositório. Não é necessário FTP. Se preferir instalar sem download, informe o caminho completo de uma cópia local do mesmo ZIP. O instalador usa `curl` para baixar e `unzip` para extrair.

- O instalador verifica o SHA-256 do ZIP e do executável BTUN 1.0.44, seleciona AMD64 ou ARM64 e cria o serviço `btun-bhttp2.service`. A porta de entrada padrão é **7080/TCP**; o destino padrão é o SSH da própria VPS, em **127.0.0.1:22**. Se a porta estiver em uso ou o destino não responder como SSH, a instalação para sem alterar outros serviços.
- Se houver firewall na VPS ou na nuvem, permita a porta TCP escolhida somente para as redes autorizadas. O script não modifica firewall, OpenSSH, HCR, BHTTP antigo, BadVPN ou HAProxy.
- No Painel LumeX, crie um perfil **SSH BHTTP v2** com o endereço da VPS, a porta pública escolhida e o fingerprint SHA-256 da chave do OpenSSH. Use LumeX 5.0.33 ou posterior. O perfil **SSH BHTTP** anterior permanece disponível e não é o mesmo modo.
- Use **2. Alterar portas** para trocar a porta TCP de entrada ou a porta SSH local, sem precisar do ZIP novamente. O menu mostra as portas e o estado. Se o serviço estiver ativo, só o BTUN reinicia; se estiver parado, continua parado. Ajuste o perfil LumeX e o firewall se mudar a porta pública.
- Para copiar a chave do servidor no LumeX, use **VER SHA256 DO SSH**: **2 → 18 → 9** (BTUN), **2 → 6 → 5** (BHTTP legado) ou **2 → 3 → 3** (HCR). O menu mostra um fingerprint completo recomendado para o LumeX, preferindo ECDSA quando disponível. **VER OUTRAS CHAVES** fica separado: **2 → 18 → 10** (BTUN), **2 → 6 → 6** (BHTTP legado) ou **2 → 3 → 4** (HCR). O app pode negociar outra chave; a seleção visual não muda a validação SSH. O instalador BTUN também mostra os fingerprints assim que o serviço fica ativo; o SHA256 do ZIP é outra coisa.
- O submenu também permite consultar o estado e os logs, iniciar, reiniciar, parar ou remover apenas o BTUN. Uma atualização do menu não ativa o serviço automaticamente.


## TURBO MULTIPROXY

Ative os servidores de destino em portas locais distintas. No menu **2 → 16**, informe uma única porta TCP pública (por exemplo, 8080) e os destinos. Configure o mesmo endereço e porta pública em todos os clientes.

| Modo | Exemplo de destino local | Configuração do cliente |
|---|---|---|
| BHTTP | 18080 | BHTTP binário, com negociação BHP1 inicial |
| WebSocket | 18081 | HTTP/1.1, caminho `/ws` |
| HCR | 18082 | HCR v2 em modo plain |
| XHTTP | 18083 | Xray XHTTP sobre HTTP/1.1, caminho `/xhttp` |
| SSH_XHTTP | 18084 | SSH transportado por XHTTP sobre HTTP/1.1, caminho `/ssh-xhttp` |

Cada conexão TCP é encaminhada ao serviço local identificado na primeira requisição. Use caminhos separados, inclusive para requisições de upload e download. SSH_XHTTP exige um servidor que termine o transporte XHTTP e entregue o fluxo ao SSH. Informe a porta desse servidor no menu; a porta do sshd puro não interpreta XHTTP. Clientes que usam uma variante diferente de SSH_XHTTP precisam de um destino compatível.

O arquivo `core/turbo-multiproxy/ssh-xhttp.example.json` é um exemplo de destino Xray separado para XHTTP com encaminhamento fixo ao SSH local. Em uma VPS com Xray instalado, valide com `xray run -test -config /etc/vps-manager/core/turbo-multiproxy/ssh-xhttp.example.json`. Para um teste em primeiro plano, execute o mesmo comando sem `-test` e mantenha-o em execução durante o teste do cliente. Ajuste as portas no exemplo conforme a VPS.

O multiplexador escuta em TCP sem TLS, inclusive quando a porta escolhida é 443. Configure HTTP/1.1 nos clientes HTTP desta entrada. HTTP/2, HTTP/3, WSS e HCR sobre TLS exigem outra configuração. Para conexões HCR e BHTTP com prefixos em comum, o multiplexador usa o identificador de sessão anunciado no probe BHP1. Os destinos HCR e XHTTP são opcionais e podem ficar desativados.

Em instalação existente com o novo proxy já instalado, acrescente a `/etc/turbo-multiproxy.conf` as portas `HCR`, `XHTTP`, `SSH_XHTTP` e os caminhos `XHTTP_PATH`, `SSH_XHTTP_PATH`. Aplique com `systemctl restart turbo-multiproxy`. Libere a porta pública no firewall.

## Diagnóstico e testes

Para conferir as portas no Painel LumeX, execute `menussh --resumo-lumex` e cole a linha LX1 em **Reconexão → Conferir portas do VPS-MANAGER**. A letra S indica escuta fora do loopback, L indica escuta apenas local, N indica ausência de escuta e U indica consulta indisponível. A leitura local não comprova acesso externo.

| Sintoma | Como verificar |
|---|---|
| O comando menussh não abre o painel | Verifique se a instalação terminou e execute `command -v menussh`. |
| Porta ocupada ou conexão recusada | Execute `ss -ltnp`, confira qual serviço escuta na porta e revise o firewall. |
| A conexão abre, mas o SSH recusa o login | Confira a validade da conta, as credenciais e a porta SSH usada pelo serviço. |
| O BHTTP direto funciona, mas a porta compartilhada falha | Confira o destino local configurado em **2 → 16** e consulte o log do multiplexador. |
| WebSocket não conecta | Confira a porta pública, o caminho do cliente e se o servidor de destino aceita WS sem TLS. |

Para consultar as últimas mensagens dos serviços TURBO:

```bash
journalctl -u turboproxy.service -n 50 --no-pager
journalctl -u turbo-multiproxy.service -n 50 --no-pager
```

O motor BHTTP passou pelo autoteste BHP1. O encaminhamento simultâneo de BHTTP e WebSocket foi testado localmente. Para validar Bilola Tunnel, DTunnel ou HTTP Custom, registre a versão do aplicativo e teste login, transferência nos dois sentidos e reconexão na VPS. Ao compartilhar logs, oculte senhas, tokens e UUIDs.

## Projetos de origem

O VPS-MANAGER integra o gerenciamento Xray e o bot do XRAY2026, a integração BHTTP DTunnel e o motor SuperFlash BHTTP 2.4.1 utilizado pelo TURBOProxy-VPN. A licença do componente Xray está em `core/xray/LICENSE`.

- [VPS-MANAGER](https://github.com/PhoenixxZ2023/VPS-MANAGER)
- [XRAY2026](https://github.com/PhoenixxZ2023/XRAY2026)
- [BHTTP-DTUNNEL](https://github.com/PhoenixxZ2023/BHTTP-DTUNNEL)
- [SuperFlash BHTTP](https://github.com/apksdemons/BHTTP)

### Temas do menu SSH

O menu usa o tema Ciano por padrão e reconhece as preferências salvas
para Grade e Console Clássico. A preferência vale para os três menus: principal, Gestão de Usuários SSH
e Conexões e Protocolos. Em terminais estreitos, a Grade usa uma coluna. As
opções e os comandos existentes mantêm seus números. O Ciano coloca a visão
geral e os atalhos em um quadro mais estreito. O status exibe apenas serviços ativos e suas portas em **2. Conexões e
Protocolos**. Quando há espaço, a coluna esquerda lista 1–10 e 0; a direita
lista 11–21. No Ciano, todo o submenu fica dentro da moldura. Os itens usam
a numeração [01], [02] etc.; é possível digitar com ou sem o zero inicial.
Em terminais estreitos, os atalhos são exibidos em uma coluna.

ON indica que o serviço está ativo localmente. A porta só aparece quando o manager
consegue associar um socket ativo ao processo da unidade; `*` indica loopback
e `?` indica que o dado não pôde ser confirmado. O quadro não é um teste de
acesso externo e trocar o tema não inicia ou para serviços.

### CheckUser LumeX no OpenSSH

Abra **09. CHECKUSER LUMEX** no menu principal. A opção 07 pertence ao instalador legado.

- **01. INSTALAR CHECKUSER LUMEX**: instala ou repara o subsistema, instala `acl`
  e o compilador se faltarem e prepara as permissões das contas SSH gerenciadas.
  Não liga nem desliga a consulta global.
- **02. ATIVAR/DESATIVAR CHECKUSER LUMEX**: muda o estado global.
- **00. VOLTAR AO MENU PRINCIPAL**.

Uma instalação nova do VPS-MANAGER executa a preparação automaticamente e deixa
a consulta global desligada. Atualizações não aplicam a preparação por conta própria.
Contas criadas pelo menu SSH após a preparação recebem a regra automaticamente,
mesmo com a consulta desligada. Ao ligar, apenas as contas validadas ganham acesso
ao subsistema restrito, nunca a um terminal. O menu informa contas com pendências.

O Manager aplica `PermitUserRC no` somente às contas locais gerenciadas e
concede leitura apenas do próprio limite quando necessário. Valida a configuração
SSH e restaura a anterior se a recarga falhar. Não altera PAM, `ForceCommand`,
`MaxSessions`, a política dos administradores nem ACLs de terceiros.
Requer Python 3, o Include padrão `/etc/ssh/sshd_config.d/*.conf` e OpenSSH ativo.
Políticas dependentes da origem precisam ser verificadas na origem real.

Compatível com SSH direto e SSH + BHTTP clássico quando o painel e o app
permitem o aviso. Não usa porta adicional nem recebe a senha do cliente.
Em migrações, a instalação preserva leitores individuais antigos; a primeira
ativação global conclui a migração para o novo controle.

Ao desligar, o subsistema para de fornecer dados sem reiniciar o SSH ou
encerrar conexões. A instalação e as restrições ficam prontas para reativação.
O CheckUser informa o limite; não altera a regra de limite de conexões.

### CheckUser LXPROTO BHTTP / XHTTP

Atualize o menu em `menussh` → 06. Em Linux x86_64, escolha **09 → 03 → 01** para instalar e ativar. O instalador prepara o núcleo local do BTUN Completo se estiver ausente, verifica o pacote por SHA-256 e habilita a API no boot. O teste local exige HTTP 401 sem credencial. Se houver um núcleo ou perfil LXPROTO rodando na primeira instalação, pare-o em 02 → 21. O BHTTP SSH pode permanecer ligado.

O submenu 02 liga ou desliga a API. A instalação não inicia perfis de túnel nem modifica o firewall ou o Nginx. Com o aviso de perfil pendente, configure e inicie o transporte desejado em 02 → 21. Use 09 → 05 para publicar as duas APIs ou o modelo nginx-location.conf de /usr/local/lib/lumex-lxproto-checkuser para integrar apenas /v1/checkuser ao seu próprio proxy. A porta 18443 deve permanecer local. O cliente 6.3.0 usa a prova da sessão, sem token digitado. As opções 03/04 do submenu LXPROTO destinam-se ao cliente legado.

### [22] FAST DNS (SlowDNS/DNSTT)

Em `menusssh → 02 → 22`, use **01 INSTALAR / ATUALIZAR FAST DNS**.
A opção abre o `setup.sh` original adaptado para baixar `install.sh` e `slowdns`
deste repositório. Depois, use **02 ABRIR MENU ORIGINAL** ou digite `sdns`.
Não é preciso enviar o ZIP para a VPS. A opção 05 permanece independente.

Arquivos de [Willapela/slowdn](https://github.com/Willapela/slowdn/tree/c134b535122f072bc74b966ae517fb9d988ee033), republicados com autorização.
O binário Linux **AMD64** não foi alterado (SHA-256:
`a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d`).

O instalador original pede domínio NS e destino SSH, usa **UDP 53** e ativa
`slowdns.service` na inicialização. Configure a delegação DNS antes de instalar.
O setup pode oferecer a desativação do stub do `systemd-resolved` e libera UDP
53 se o UFW estiver ativo. Não rode dois servidores DNS no mesmo IP/porta.

No LumeX, use o modo SlowDNS/DNSTT com o domínio, a chave pública do menu
e as credenciais da conta SSH. Nunca informe a chave privada no app.
No menu **02 GERENCIAR FAST DNS**, use **09 VER FINGERPRINT SSH** para
consultar as chaves oferecidas pelo OpenSSH local configurado no túnel.
A opção **10 SHA-256 DO BINÁRIO** mostra o checksum do arquivo instalado.
São informações diferentes da chave pública DNSTT da opção 01.
Essas consultas não reiniciam nem modificam serviços, chaves ou firewall.

### [23] NEW-SLOW (HTTP CUSTOM)

Abra **02 · Conexões e Protocolos → 23 · New-Slow (HTTP Custom)**, logo abaixo do FAST DNS. O submenu segue o tema do VPS-MANAGER. Em Linux x86-64, **01** prepara o serviço sem iniciá-lo e **02** inicia. **04** exibe o subdomínio e somente a chave pública do New-Slow; **03** para apenas esse serviço. O binário vem do [repositório de origem](https://github.com/decodezsniff-art/New-Slow), com revisão fixa e verificação SHA-256. O VPS-MANAGER usa seu próprio instalador e menu; os scripts avulsos não são executados pelo menu. A opção **08** aponta para o [pacote em português](vendor/new-slow), com o binário x86-64 original e os scripts traduzidos. No submenu, **05** mostra os logs, **06** reinicia apenas o New-Slow e **07** mostra o SHA-256 do binário instalado.

O New-Slow usa a porta UDP 53 e encaminha para o OpenSSH local em TCP 22. Use um subdomínio delegado ao servidor da sua VPS e a chave pública exibida nesse submenu. Na mesma interface/porta, não rode New-Slow, DNSTT oficial e FAST DNS ao mesmo tempo. O menu não para outros serviços, não altera o firewall e não inicia o serviço automaticamente. A integração é para teste com o HTTP Custom; não é uma garantia de compatibilidade com LumeX ou outros clientes DNSTT.
