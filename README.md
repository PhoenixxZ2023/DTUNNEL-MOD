# Painel LumeX

Servidor gRPC completo, Painel Administrativo Web, Gerenciador CLI interativo e automação de patch/assinatura de APK para o cliente nativo **LumeX**.

Repositório oficial: [`PhoenixxZ2023/PAINEL-LumeX`](https://github.com/PhoenixxZ2023/PAINEL-LumeX)

---

## Instalação 

```bash
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/PAINEL-LumeX/main/install.sh -o /tmp/lumex-install.sh && bash /tmp/lumex-install.sh
```

Escolha a opção 01. O menu copia os arquivos locais para /opt/lumex-repo.
O install.sh incluído no ZIP também abre o menu local.

O instalador mostra o commit que será executado como root e pede confirmação. Para instalar uma
versão específica (recomendado: um commit que você revisou), baixe o `install.sh` desse mesmo commit
e informe a referência:

```bash
REF=<hash-do-commit>
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/PAINEL-LumeX/$REF/install.sh -o /tmp/lumex-install.sh \
  && LUMEX_REF=$REF bash /tmp/lumex-install.sh
```

Após a primeira execução, você pode abrir o gerenciador interativo de qualquer diretório da VPS digitando apenas:

```bash
lumex
```

---

## Estrutura do Repositório

```text
Painel LumeX/
├── install.sh                   # Instalador rápido do repositório e do comando global 'lumex'
├── menu.sh                      # Gerenciador interativo CLI (instalar, domínio Cloudflare, portas, status, logs)
├── install-all.sh               # Instalação completa (Servidor gRPC/Painel + ambiente de build Android APK)
├── lumex-server/              # Servidor gRPC + Painel Administrativo Web (Node.js)
│   ├── install.sh               # Instalador do serviço systemd (usuário `lumex`), TLS e chaves ECDSA
│   ├── package.json
│   ├── protos/                  # Definições gRPC (ConfigService, AppConfigService, TextService, DeviceService)
│   ├── public/                  # Interface web do painel (conexões, temas, preview mobile, logs e build APK)
│   ├── src/                     # Backend gRPC/HTTP, autenticação, criptografia e builder
│   └── templates/               # Modelos de ambiente (.env) e dados iniciais (JSON)
└── lumex-apk-builder/                 # Ferramentas de patch e assinatura do APK Android
    ├── apk/                     # Coloque aqui o APK base (LumeX-VPN-5.0.7.apk)
    ├── patch/patch_apk.py       # Patch de endpoint, Network Security Config, CA e chave pública ECDSA
    ├── sync_keys.sh             # Sincronização das chaves públicas da VPS via SCP
    └── build_apk.sh              # Descompilação, patch, zipalign e assinatura com apksigner
```

---

## Recursos do Gerenciador (`menu.sh` / `lumex`)

* **`[01]` Instalar / Reinstalar Painel e Servidor:** instala o servidor gRPC + painel web e, opcionalmente, todo o ambiente Android (`openjdk`, `apktool`, `apksigner`, `zipalign`).
* **`[02]` / `[03]` / `[04]` Controle de Serviço:** iniciar, parar e reiniciar o `lumex-server` via `systemd`.
* **`[05]` Adicionar Domínio / Subdomínio (Cloudflare):** atualiza `DT_PUBLIC_HOST`, regenera o certificado TLS do servidor gRPC com SAN (`DNS:seu-dominio`) mantendo a mesma CA raiz e configura Nginx + SSL Let's Encrypt opcionalmente.
* **`[06]` / `[07]` Alterar Portas:** troca a porta padrão do Painel Web (`8080`) ou do servidor gRPC (`8443`), atualizando Nginx e UFW automaticamente.
* **`[08]` / `[09]` / `[10]` Credenciais, Logs e Desinstalação:** exibe URL e usuário (a senha só aparece se ainda for a inicial), monitora `/var/log/lumex-server.log` em tempo real e permite desinstalação limpa.
* **`[11]` Redefinir senha do painel:** gera uma nova senha aleatória e encerra todas as sessões (use se esqueceu a senha trocada no painel).

---

## Compilação e Assinatura do APK (`lumex-apk-builder`)

### Opção 1: Direto pelo Painel Web (na própria VPS)
1. Na instalação pelo menu (`lumex` → opção `01`), responda **`S`** para instalar o ambiente de Build APK.
2. Envie o APK original para `/var/lib/lumex/apk-build/lumex-apk-builder/apk/LumeX-VPN-5.0.7.apk` (`chown lumex:lumex` no arquivo).
3. Preencha keystore (`.jks`), alias e **senha obrigatória** (`DT_APK_SIGNING_KEY_PASS`, sem valor padrão) em `/etc/lumex-apk-build.env` e reinicie o serviço.
4. No painel web, acesse **Build APK** e clique em **Gerar APK agora**.

### Opção 2: Manualmente em um PC Linux / WSL
```bash
cd lumex-painel/lumex-apk-builder
chmod +x sync_keys.sh build_apk.sh
./sync_keys.sh SEU_IP_OU_DOMINIO root
./build_apk.sh SEU_IP_OU_DOMINIO 8443
```
O APK final assinado será gerado em `lumex-apk-builder/dist/LumeX-VPN.apk`.

---

## Segurança e Boas Práticas

* **Serviço sem root:** o `lumex-server` roda como o usuário de sistema `lumex`, com `NoNewPrivileges`, `ProtectSystem=strict` e `ProtectHome`. Dados em `/opt/lumex-server/data`; chaves do serviço e ambiente de build em `/var/lib/lumex`. A chave privada da CA fica só em `/root/lumex-secure/ca.key` (o serviço não tem acesso).
* **Painel atrás de HTTPS:** pelo menu `[05]`, após emitir o SSL, o painel passa a escutar apenas em `127.0.0.1` (`DT_PANEL_BIND`) e a porta dele é fechada no UFW. Sem isso o painel usa HTTP puro. O cookie de sessão recebe `Secure` automaticamente quando o acesso é por HTTPS.
* **Proteção de login:** 5 tentativas erradas bloqueiam o IP por 15 minutos (HTTP 429). Atrás do Cloudflare com proxy laranja o Nginx enxerga o IP da Cloudflare; nesse caso configure `real_ip` no Nginx.
* **Configurações são públicas no gRPC:** o app não se autentica, então qualquer cliente que alcance `host:porta` baixa todas as conexões, **incluindo usuário/senha/UUID preenchidos**. Use credenciais que possam ser públicas (ex.: contas de teste limitadas). O servidor limita a `DT_GRPC_RATE_LIMIT` requisições/min por IP (padrão 300; `0` desativa) para dificultar varredura em massa.
* **Senha da keystore:** só por ambiente (`env:`), nunca na linha de comando, e sem senha padrão embutida. O build recebe um ambiente mínimo (sem `DT_PANEL_PASS`).
* **Nunca envie chaves privadas para o GitHub:** arquivos `.pem`, `.key`, `.jks` e `.env` devem permanecer exclusivamente na VPS (`/var/lib/lumex/secure`, `/root/lumex-secure` e `/etc/`).
* **Altere a senha inicial do painel:** use o botão **Alterar senha** no rodapé do menu lateral do painel web logo após o primeiro acesso.
* **Logs:** `/var/log/lumex-server.log` é rotacionado semanalmente (ou a cada 10 MB) pelo logrotate.

### Instalação LumeX

O painel usa sua própria conta de serviço, diretórios, credenciais e certificados. Uma instalação anterior continua com seus próprios dados. Para testar os dois painéis na mesma VPS, escolha portas web e gRPC livres. A base LumeX VPN 5.0.5 usa o pacote Android com.phoenixxz2023.lumex.vpn. Gere o APK no painel para vinculá-lo ao servidor.

### Atualizar uma VPS já instalada

No gerenciador, use **13 — Atualizar gerenciador, painel e compilador**.
A atualização usa a branch `main`. O comando abaixo oferece o mesmo fluxo
quando o menu instalado é anterior à opção 13. Execute como root.

```bash
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/PAINEL-LumeX/main/atualizar.sh -o /tmp/lumex-atualizar.sh && bash /tmp/lumex-atualizar.sh
```

O serviço ativo faz uma breve pausa durante a troca. A atualização preserva
dados, certificados, configurações da VPS e bases APK. Ao concluir, informa o
commit e o diretório do backup. Em caso de falha na troca ou na inicialização,
tenta restaurar a versão anterior. Para testar uma branch, defina
`LUMEX_REF` ao executar o atualizador.

## Perfis BTUN no LumeX VPN 5.0.7

Em Conexões, selecione SSH BHTTP, SSH XHTTP ou um dos transportes DTPROTO (TCP, BHTTP, XHTTP). Cadastre a conta no servidor de destino. O usuário pode informar suas credenciais no app. Nos perfis SSH, copie o fingerprint SHA256 da chave pública do sshd para o painel.

Em XHTTP, configure o Host HTTP que o servidor encaminha ao destino, o endereço e a porta do proxy e o SNI do certificado. O serviço precisa oferecer XHTTP sobre TLS com HTTP/2. SSH XHTTP encaminha ao SSH e DTPROTO XHTTP encaminha ao núcleo BTUN. O transporte XHTTP do Xray/VLESS tem configuração própria.

Na configuração dedicada de exemplo do servidor BTUN 1.0.44, DTPROTO recebe TCP em 7300, BHTTP em 7080 e XHTTP em 7443. Use as portas reais da sua instalação. O protocolo BTUN envia a autenticação no fluxo de transporte. Para proteger as credenciais em redes públicas, use XHTTP com TLS ou TCP com um terminador TLS e SNI correspondente. A instalação do painel não instala nem modifica esses serviços.
