# HCR FORJADO no VPS-MANAGER

No menu principal do `menussh`, opção 19 → 1 instala o executável original do Forjado, AMD64 ou ARM64, com SHA-256 verificado. A opção 6 aceita o ZIP original para uso offline. Nenhum APK de terceiros é distribuído.

O serviço continua separado como `hcr-turbo.service`, com escuta local e início manual. O HCR 2.0 não é alterado. Uma unidade da versão anterior permanece gerenciável pelo menu, sem substituição automática do binário instalado.

As entradas antigas `hcr-turbo-linux-*`, código Go e ZIP do TURBO ficam no repositório para preservar compatibilidade de menus e builds anteriores. Elas não são fonte dos executáveis originais do Forjado usados na opção 1.

A porta é verificada antes de instalar, alterar ou iniciar. Se estiver ocupada, o menu informa o conflito sem parar outro serviço. Status e logs aparecem sem cortar as linhas.
