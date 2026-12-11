# HCR Gamer no VPS-MANAGER

Entre em **menussh → 2 → 20 (HCR GAMER)**. Instale automaticamente ou use o ZIP original local. O menu gerencia exclusivamente `hcr-gamer.service`: iniciar, parar, status, logs, alterar porta e desinstalar com confirmação.

- Somente Linux **amd64**. O pacote original não inclui ARM64 nem fonte do binário.
- O instalador próprio verifica SHA-256 e não executa o script original. Ele baixa apenas o binário do [commit fixado](https://github.com/decodezsniff-art/hcr-New-Game/tree/6f189870e6bb316607eca25bd49a970eadc3dc8a); não republica os executáveis.
- O serviço não roda como root, não inicia sozinho e não altera firewall, SSH, BBR, Painel LumeX nem as demais variantes do HCR.
- Escuta local em `127.0.0.1:18882` por padrão e encaminha ao SSH em `127.0.0.1:22`. Esta opção não expõe uma porta pública e não confirma compatibilidade com o app LumeX ou com o HTTP Custom.
