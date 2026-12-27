# PAINELWEB SSH com HTTP 81 e HTTPS 443

No VPS-MANAGER: **[05] Gerenciar Painel Web → [08] HTTPS com Nginx →
[03] HTTP 81 / HTTPS 443 (DNS MANUAL)**. O Nginx já deve estar instalado.
A porta 81 redireciona para HTTPS; o painel não aceita login por HTTP.
O backend local mantém a configuração existente, normalmente 8181.

A opção solicita ao Certbot validação DNS manual. Crie o TXT indicado pelo
Certbot na zona DNS e espere sua publicação antes de confirmar. Não é
necessário token de API nem abertura automática de portas. O site anterior
continua no ar durante a emissão. Só depois de obter o certificado o
gerenciador altera o vhost dedicado, testa as duas portas e restaura a
configuração anterior se a verificação falhar. A opção anterior, com
HTTP-01 na porta 80, continua disponível para quem a usa.

O certificado desta opção usa o nome vps-ssh-DOMÍNIO-dns e precisa ser
renovado manualmente antes do vencimento. Use o comando mostrado ao final
da configuração e recarregue o Nginx após validar com nginx -t.

Não são alterados vhosts ou certificados de outros serviços. Antes de
destinar a porta 80 a outro processo, confira quais certificados em uso
ainda dependem de HTTP-01 (por exemplo, um painel LumeX) e migre a renovação
deles separadamente. Verifique a porta com ss, pois outro vhost pode
continuar usando a 80.
