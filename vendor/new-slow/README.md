# New-Slow: menu de gerenciamento

Edição em português do Brasil do [pacote New-Slow](https://github.com/PhoenixxZ2023/VPS-MANAGER/tree/20f5c6d4fa62520c22c9a0d9bb4dfb8a1c742344/vendor/new-slow), republicado com autorização. O menu independente gerencia o serviço `slowdns.service`, consulta as portas em escuta, reconfigura o endereço UDP, gerencia a regra correspondente no UFW e exibe os registros e a chave pública. As cores são desativadas quando a saída não é um terminal.

O instalador do serviço foi adaptado de um script distribuído com o pacote ePro. A origem não forneceu licença para o instalador. Esta edição não reivindica sua autoria nem concede direitos adicionais. O binário estático `slowdns` foi fornecido pelo proprietário da origem, que confirmou a autorização para publicá-lo. O binário permanece intacto; o instalador de VPS nova verifica seu SHA-256 antes de instalá-lo.

## Pelo VPS-MANAGER (recomendado)

Abra **Conexões e Protocolos → [23] NEW-SLOW (HTTP CUSTOM)**. A opção **[01] INSTALAR / PREPARAR** usa o instalador isolado do VPS-MANAGER, não os instaladores avulsos desta pasta. Use **[02] INICIAR** quando quiser ativar o serviço e **[04] VER DADOS DO PERFIL** para consultar os dados públicos. Esta integração é destinada ao HTTP Custom; não foi validada no LumeX.

## Requisitos dos scripts avulsos

- Ubuntu ou outro Linux com **systemd ativo**, Bash e comandos como `systemctl`, `ss`, `ip`, `install` e `stat`.
- O binário fornecido é Linux x86-64. Para ARM64, é necessário um binário compatível.
- Para uma instalação existente, mantenha `install.sh`, `manage.sh`, `slowdns.env` e os demais arquivos da instalação em uma pasta dedicada.
- Privilégios de root para instalar e controlar o serviço. O UFW é opcional e deve estar instalado e ativo para gerenciar sua regra UDP local. O firewall do provedor é separado.
- A escuta direta em UDP 53 requer `iptables` e/ou `ip6tables`, de acordo com os endereços de escuta.

O instalador verifica os recursos necessários sem depender da opção `--value` do systemd. A compatibilidade depende dos requisitos acima, não de uma lista fixa de versões. Nem todas as versões históricas foram testadas. Consulte o [ciclo de vida oficial do Ubuntu](https://ubuntu.com/about/release-cycle).

## Instalação independente em uma VPS nova

Em Ubuntu x86-64, o arquivo `install-new-vps.sh` instala dependências de rede, baixa e verifica o binário, baixa os scripts em português, valida seus SHA-256 e abre o assistente. Use-o somente em uma VPS nova, depois de revisar os scripts. Ele exige root, systemd ativo e que `/opt/slowdns-epro` não exista ou esteja vazia. O instalador não cria registros DNS nem altera regras no painel do provedor.

## Instalação manual e acesso ao menu

Em uma pasta dedicada, mantenha o binário compatível `slowdns` ao lado de `install.sh` e `manage.sh`. Revise os arquivos antes de executar o instalador. Para instalar ou reaplicar uma configuração existente, o comando do instalador é `sudo bash /caminho/da/instalacao/install.sh install`.

Após iniciar o serviço com sucesso, o instalador cria `/usr/local/bin/slow-menu` como link para `manage.sh`, se o script estiver ao lado do instalador. Abra com `sudo slow-menu`. Se o caminho já existir e não apontar para o menu, o instalador avisa e não o sobrescreve. Verifique qualquer comando já existente antes de alterá-lo.

Para adicionar o menu a uma instalação existente, coloque `manage.sh` ao lado de `install.sh` e execute o comando de instalação acima. Isso reinicia o serviço com a configuração salva e cria o comando se o caminho estiver livre. O menu resolve seu próprio link para encontrar a pasta de instalação.

## Opções do menu independente

1. Ver o estado de `slowdns.service`.
2. Iniciar o serviço.
3. Parar o serviço.
4. Reiniciar o serviço.
5. Ver a configuração sem segredos, as portas em escuta e o estado do UFW.
6. Reconfigurar IP, porta UDP, domínio ou destino. O serviço é parado e o instalador solicita os dados novamente. As chaves são preservadas. Se a alteração falhar, o menu tenta restaurar a configuração anterior.
7. Permitir ou remover a regra UFW da porta UDP configurada. A remoção exige confirmação.
8. Mostrar `server.pub` para copiar para o HTTP Custom.
9. Consultar as últimas 80 linhas dos registros do serviço.
10. **Desinstalar e apagar tudo.** Remove o serviço e apaga a pasta dedicada inteira, incluindo binário, configuração e chaves. Também tenta remover a regra UDP no UFW e o link `slow-menu`, se apontar para esse menu. Exige digitar **APAGAR TUDO**.
0. Sair.

A opção 10 só aceita pastas de instalação dedicadas em `/opt/slowdns*`, `/root/slowdns*` ou `/usr/local/lib/slowdns*` e recusa pastas com `.git`. Não use essa opção se guardou outros arquivos na pasta ou se outro serviço depende da mesma regra UFW. O journal do sistema não é apagado.

## Portas e firewall

Cada instalação gerencia uma escuta UDP. A porta pode ser escolhida entre 1 e 65535. O destino (normalmente `127.0.0.1:22`) pertence a outro serviço e não é aberto nem modificado pelo menu. Escutar em várias portas ao mesmo tempo exige instâncias separadas; o menu não as cria.

Os scripts avulsos podem usar regras NOTRACK específicas para UDP 53. Eles não esvaziam as regras globais do iptables. O menu só modifica a regra explícita do UFW para a porta UDP configurada: não altera NAT, não abre portas TCP e não administra o firewall do provedor. Um serviço ativo, por si só, não confirma a delegação DNS nem o funcionamento do acesso externo.

## Chaves e privacidade

- `server.pub` é a chave pública que pode ser copiada para o cliente.
- `server.key` é a chave privada. Mantenha-a na VPS e não a compartilhe.
- Não envie ao repositório chaves geradas, `slowdns.env`, backups, registros, binários locais nem arquivos compactados da instalação. O `.gitignore` exclui os nomes mais comuns.
- As chaves são geradas por instalação e não acompanham o pacote.

O menu não oferece um shell arbitrário, não regenera chaves e não encerra processos de outros serviços para liberar portas.
