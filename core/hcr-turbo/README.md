# HCR TURBO 0.1.0 — laboratório

Instalação no VPS-MANAGER: menussh → 2 (Protocolos) → 19 → 1. O pacote é baixado deste repositório e validado antes da instalação. O ZIP contém fonte Go, executáveis Linux AMD64/ARM64 e checksums. Há também instalação via ZIP local.

O serviço separado `hcr-turbo.service` usa a interface de loopback: escuta em 127.0.0.1:18880 e encaminha para 127.0.0.1:22. Não substitui o HCR 2.0, não muda SSH/PAM/BadVPN ou firewall e não inicia automaticamente. Só use em ambiente autorizado de teste.

O perfil Android correspondente é experimental e exige um APK de laboratório. HCR TURBO não é um fallback de HCR 2.0.

Na opção 19, escolha a porta local na instalação ou altere depois na opção 7. Parar (3) libera a porta. Desinstalar (8) pede confirmação e remove apenas a unidade e o binário HCR TURBO.

Estrutura: `install.sh` instala; `menu.sh` abre o submenu; `bin/` contém binários e SHA-256 por arquitetura; `source/` contém os arquivos Go; `compilar.sh` compila para AMD64 e ARM64. A opção automática baixa apenas o binário da arquitetura detectada e verifica seu SHA-256. O ZIP original permanece disponível para instalação manual.

A opção 9 aceita o ZIP original do Forjado validado por SHA-256, seleciona e confere o executável exato da arquitetura. Não distribui o ZIP de terceiros, não executa o instalador original e não usa o nome de serviço do HCR 2.0. Uma instalação existente não é sobrescrita. A unidade continua restrita ao loopback.
