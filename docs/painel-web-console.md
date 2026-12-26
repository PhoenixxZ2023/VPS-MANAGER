# PAINELWEB SSH: integração em fases

Referência de interface: terminal com estados legíveis, indicadores pequenos,
atalhos e uma lista que funcione em telas estreitas. A implementação web usa a
marca do VPS-MANAGER e mantém os temas existentes no seletor.

## Etapa 1: console web

Visão geral com CPU, RAM e disco, lista compacta de contas SSH, Conexões com
portas observadas na VPS, Monitor, e status somente leitura do bot oficial.
Instalação e controle do bot continuam no menu [11] de `menusssh`.
Não se lê credencial do bot e não se instala bot de venda ou integração Pix.

## Integrações seguintes

1. **Auditoria:** distinguir contagem de usuários e sessões. Medir falhas,
   reinícios, CPU/RAM e tráfego com intervalos e fontes explícitas. Tráfego por
   cliente só aparece quando houver uma fonte confiável por conta ou
   protocolo. Sem inferir uso por cliente a partir do total da VPS.
2. **Ferramentas de diagnóstico:** Speedtest sob demanda, com um único teste
   por vez e aviso de consumo; mostrar separadamente escuta local, firewall
   local e teste externo para as portas do próprio servidor.
3. **CheckUser e dispositivos:** aproveitar o CheckUser do VPS-MANAGER e mostrar
   os recursos que cada protocolo realmente suporta, sem trocar credenciais
   nem aplicar bloqueio global por identificação do aparelho.

Não incluir NTProxy. Não alterar portas públicas, firewall, Nginx/HTTPS,
OpenSSH ou LumeX como efeito colateral do novo painel.
