# 📦 Binários via release (`binarios-v1`)

Os protocolos com binários próprios do VPS-MANAGER baixam os binários dos
**assets da release `binarios-v1`** deste repositório, com SHA-256 verificado
nos instaladores. Enquanto a release não existir, cada instalador cai
automaticamente para o caminho antigo (`raw.githubusercontent.com/.../main/...`),
então nada quebra. **Todos** os binários foram migrados, incluindo New-Slow
(`new-slow-slowdns`, mesmo hash pinado `4a455c89…` do download atual de
`decodezsniff-art/New-Slow`, arquivo já presente em `vendor/new-slow/slowdns`)
e HCR Gamer (`hcr-gamer-server`, mesmo hash pinado `68a66ed4…` do download
atual de `decodezsniff-art/hcr-New-Game`, arquivo já presente em
`core/hcr-server`). Nenhum asset precisa ser baixado de fora: todos saem
deste repositório.

URL base: `https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1/<asset>`

## Assets para anexar na release `binarios-v1` (28 arquivos, 81154585 bytes)

Renomeie cada arquivo de origem para o nome do asset ao anexar
(os `.sha256` do btun-stack mantêm o conteúdo atual, que referencia o nome curto).

| Asset | Origem no repo | Tamanho (bytes) | SHA-256 |
|---|---|---:|---|
| `btun-stack-amd64-core` | `core/btun-stack/bin/amd64/core` | 2810936 | `fa221b6162a5a272f3ad4b7ea35409e1cc4c8d4f38291c2566b215440f25aad3` |
| `btun-stack-amd64-core.sha256` | `core/btun-stack/bin/amd64/core.sha256` | 71 | `4ef2dbd69245bfc6991a1a158285d4a90ad3f80bfbc64791487421fa87b2e74e` |
| `btun-stack-amd64-bhttp` | `core/btun-stack/bin/amd64/bhttp` | 6258850 | `cb5eff583cae3eae8bccc8ff8ebcb09cd1aef44c5f41d35235bbd046b551f2d4` |
| `btun-stack-amd64-bhttp.sha256` | `core/btun-stack/bin/amd64/bhttp.sha256` | 72 | `dd3b68950a8fd2e3cb8248446d35261633d7c1d83b1160b5fd7115ee94c9f024` |
| `btun-stack-amd64-xhttp` | `core/btun-stack/bin/amd64/xhttp` | 6230178 | `a39d35b13df7b66b3b9c0095cd2f817dfed2b7ad97fa1cd3f01ecca098f48344` |
| `btun-stack-amd64-xhttp.sha256` | `core/btun-stack/bin/amd64/xhttp.sha256` | 72 | `dea8d10f2ed73298fe22a1ff439786f26202f40b957909722393f2e850aea7a9` |
| `btun-stack-arm64-core` | `core/btun-stack/bin/arm64/core` | 2909376 | `88f06c6d2e97d667c259b625f255ff0468c48141122fede1e3a233f729b4f895` |
| `btun-stack-arm64-core.sha256` | `core/btun-stack/bin/arm64/core.sha256` | 71 | `c0d48339fd7ddb7d2fc48ded4163f2f3208e301df78395f14aaa131e9f0f1c20` |
| `btun-stack-arm64-bhttp` | `core/btun-stack/bin/arm64/bhttp` | 5767330 | `4df2f1f0aa8ab3dfcbeaaf1c9912b46ad74002c63e0ed6741ecb38956d9f9290` |
| `btun-stack-arm64-bhttp.sha256` | `core/btun-stack/bin/arm64/bhttp.sha256` | 72 | `b70fc373291ddbcb1541d372b3b795460b5da5e18f2ac84aa9f0af5d5eb2e73c` |
| `btun-stack-arm64-xhttp` | `core/btun-stack/bin/arm64/xhttp` | 5767330 | `9d02c75336f88f42021a93f6ddb33b8a767cc7c64f8586369d0bf7465e542fe7` |
| `btun-stack-arm64-xhttp.sha256` | `core/btun-stack/bin/arm64/xhttp.sha256` | 72 | `832fbb4da9ac7ed69c237c196d96a22166c79754b685d9f13ce3ad51e05142b0` |
| `Servidor-BHTTP-v2-BTUN-Linux.zip` | `core/btun/1.0.44/Servidor-BHTTP-v2-BTUN-Linux.zip` | 4769074 | `d2761b00bceae4d19b1bc2c408c7dd6a662ed0e5cb9c0d0d55ba59c3160b48c3` |
| `HCR-TURBO-0.1.0-lab-Linux.zip` | `core/hcr-turbo/HCR-TURBO-0.1.0-lab-Linux.zip` | 4158093 | `953cebf4d5af138cf258f2021f3577e565c00f51d971f84902f9d271f8955329` |
| `hcr-server-linux-amd64` | `core/hcr-turbo/bin/hcr-server-linux-amd64` | 3891200 | `799154d100aa48c65230bd3f9f7f53a2bface5c001d0e7c13ff8dde23a51b486` |
| `hcr-server-linux-arm64` | `core/hcr-turbo/bin/hcr-server-linux-arm64` | 3735552 | `0c23253815c092b22e4c8e19578d2b96ea7e7633627229fa5e865b11c57b9a1e` |
| `hcr-turbo-linux-amd64` | `core/hcr-turbo/bin/hcr-turbo-linux-amd64` | 5275808 | `b4a65015d27e7a11986031f6ca1f4bd7391e2fb629eeda10dad4af3b177fae62` |
| `hcr-turbo-linux-arm64` | `core/hcr-turbo/bin/hcr-turbo-linux-arm64` | 4849824 | `99d90d156683661d1bc578535b1b05bf7e151b129eaf2a15eca949dd3791c4f7` |
| `masterdns-amd64` | `core/masterdns/bin/masterdns-amd64` | 4616354 | `7010dc0a42a05c389baf1fd086a3d6db7aa039d603fa32aabfb5449dbf847051` |
| `masterdns-arm64` | `core/masterdns/bin/masterdns-arm64` | 4391074 | `ec9d31f90abe310e2065093acb122e6fbee0bf7be4cf0fe673b5b58a0ae3b586` |
| `turboproxy-linux-amd64` | `core/turboproxy/bin/turboproxy-linux-amd64` | 1961984 | `cc7834a4912fe46f603fd14c76e8f12062688e299d8434ba0ace28f24ab1c905` |
| `turboproxy-linux-arm64` | `core/turboproxy/bin/turboproxy-linux-arm64` | 2031616 | `d5194a717fd79048a9610f659d5a1c720cc247e5dfe552f06a4d476a62b30e3b` |
| `hcr-server` | `core/hcr-server` | 1973688 | `68a66ed49750965680315a60ce05260cdbb77c2b86b3a80938844cb4855fa085` |
| `hcr-server-v2` | `core/hcr-server-v2` | 1909796 | `d752aba7081672cc54ec97e4e21d5fe21ec33a2f4872c753e2638aec5beee124` |
| `fast-dns-slowdns` | `core/fast-dns/slowdns` | 1573712 | `a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d` |
| `lxproto-session1.zip` | `core/checkuser-auto/lxproto-session1.zip` | 2609000 | `7dc11a9c4de53fcd6243fed951f9129361e0e8352218e0d0129d7b74cc20b008` |
| `new-slow-slowdns` | `vendor/new-slow/slowdns` | 1689692 | `4a455c89e219cc7d045beaf425f3870a023056bbe593aeb9be55f2f2948f98b7` |
| `hcr-gamer-server` | `core/hcr-server` | 1973688 | `68a66ed49750965680315a60ce05260cdbb77c2b86b3a80938844cb4855fa085` |

## Como publicar

1. GitHub → repositório VPS-MANAGER → **Releases → Draft a new release**.
2. Tag: `binarios-v1` (criar nova), título: `Binários VPS-MANAGER v1`.
3. Anexar os 28 arquivos da tabela acima, com os nomes de asset exatos.
4. **Publish release**.
5. Testar numa VPS: instalar um protocolo (ex.: MasterDNS ou BTUN) e confirmar
   que baixa da release. Depois disso, fase 2: remover os binários do repo e
   os fallbacks raw.

Alternativa automática: salvar o YAML abaixo como `.github/workflows/binarios-release.yml`
e rodar manualmente (workflow_dispatch) — ele anexa os arquivos atuais do repo
na release `binarios-v1` com os nomes certos.

```yaml
name: binarios-release
on:
  workflow_dispatch:
permissions:
  contents: write
jobs:
  publicar:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Preparar assets
        run: |
          mkdir -p /tmp/assets
          for arch in amd64 arm64; do
            for n in core bhttp xhttp; do
              cp "core/btun-stack/bin/$arch/$n" "/tmp/assets/btun-stack-$arch-$n"
              cp "core/btun-stack/bin/$arch/$n.sha256" "/tmp/assets/btun-stack-$arch-$n.sha256"
            done
          done
          cp core/btun/1.0.44/Servidor-BHTTP-v2-BTUN-Linux.zip /tmp/assets/
          cp core/hcr-turbo/HCR-TURBO-0.1.0-lab-Linux.zip /tmp/assets/
          cp core/hcr-turbo/bin/hcr-server-linux-amd64 core/hcr-turbo/bin/hcr-server-linux-arm64 /tmp/assets/
          cp core/hcr-turbo/bin/hcr-turbo-linux-amd64 core/hcr-turbo/bin/hcr-turbo-linux-arm64 /tmp/assets/
          cp core/masterdns/bin/masterdns-amd64 core/masterdns/bin/masterdns-arm64 /tmp/assets/
          cp core/turboproxy/bin/turboproxy-linux-amd64 core/turboproxy/bin/turboproxy-linux-arm64 /tmp/assets/
          cp core/hcr-server core/hcr-server-v2 /tmp/assets/
          cp core/fast-dns/slowdns /tmp/assets/fast-dns-slowdns
          cp core/checkuser-auto/lxproto-session1.zip /tmp/assets/
          cp vendor/new-slow/slowdns /tmp/assets/new-slow-slowdns
          cp core/hcr-server /tmp/assets/hcr-gamer-server
          ls -la /tmp/assets
      - name: Publicar release binarios-v1
        uses: softprops/action-gh-release@v2
        with:
          tag_name: binarios-v1
          name: Binários VPS-MANAGER v1
          files: /tmp/assets/*
```

## Fase 2 (depois da release validada)

- Remover do repo os binários listados na tabela (o histórico do Git mantém
  cópias antigas; clone raso `--depth 1` evita baixar esse peso).
- Remover os fallbacks `raw.githubusercontent.com` dos instaladores.
- Novas versões de binário: publicar `binarios-v2` e atualizar URLs + hashes.
