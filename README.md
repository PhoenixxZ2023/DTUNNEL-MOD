# DTUNNEL-Mod

Servidor gRPC completo, Painel Administrativo Web, Gerenciador CLI interativo e automação de patch/assinatura de APK para o cliente nativo **DTunnel**.

Repositório oficial: [`PhoenixxZ2023/DTUNNEL-Mod`](https://github.com/PhoenixxZ2023/DTUNNEL-Mod)

---

## Instalação 

```bash
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/DTUNNEL-MOD/main/install.sh -o /tmp/dtunnel-install.sh && bash /tmp/dtunnel-install.sh
```

Escolha a opção 01. O menu copia os arquivos locais para /opt/dtunnel-repo.
O install.sh incluído no ZIP também abre o menu local.

O instalador mostra o commit que será executado como root e pede confirmação. Para instalar uma
versão específica (recomendado: um commit que você revisou), baixe o `install.sh` desse mesmo commit
e informe a referência:

```bash
REF=<hash-do-commit>
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/DTUNNEL-MOD/$REF/install.sh -o /tmp/dtunnel-install.sh \
  && DTUNNEL_REF=$REF bash /tmp/dtunnel-install.sh
```

Após a primeira execução, você pode abrir o gerenciador interativo de qualquer diretório da VPS digitando apenas:

```bash
dtunnel
```

---

## Estrutura do Repositório

```text
DTUNNEL-Mod/
├── install.sh                   # Instalador rápido do repositório e do comando global 'dtunnel'
├── menu.sh                      # Gerenciador interativo CLI (instalar, domínio Cloudflare, portas, status, logs)
├── install-all.sh               # Instalação completa (Servidor gRPC/Painel + ambiente de build Android APK)
├── dtunnel-server/              # Servidor gRPC + Painel Administrativo Web (Node.js)
│   ├── install.sh               # Instalador do serviço systemd (usuário `dtunnel`), TLS e chaves ECDSA
│   ├── package.json
│   ├── protos/                  # Definições gRPC (ConfigService, AppConfigService, TextService, DeviceService)
│   ├── public/                  # Interface web do painel (conexões, temas, preview mobile, logs e build APK)
│   ├── src/                     # Backend gRPC/HTTP, autenticação, criptografia e builder
│   └── templates/               # Modelos de ambiente (.env) e dados iniciais (JSON)
└── dtunnel-mod/                 # Ferramentas de patch e assinatura do APK Android
    ├── apk/                     # Coloque aqui o APK base (DTunnel_5.0.0.apk)
    ├── patch/patch_apk.py       # Patch de endpoint, Network Security Config, CA e chave pública ECDSA
    ├── sync_keys.sh             # Sincronização das chaves públicas da VPS via SCP
    └── make_mod.sh              # Descompilação, patch, zipalign e assinatura com apksigner
```

---

## Recursos do Gerenciador (`menu.sh` / `dtunnel`)

* **`[01]` Instalar / Reinstalar Painel e Servidor:** instala o servidor gRPC + painel web e, opcionalmente, todo o ambiente Android (`openjdk`, `apktool`, `apksigner`, `zipalign`).
* **`[02]` / `[03]` / `[04]` Controle de Serviço:** iniciar, parar e reiniciar o `dtunnel-server` via `systemd`.
* **`[05]` Adicionar Domínio / Subdomínio (Cloudflare):** atualiza `DT_PUBLIC_HOST`, regenera o certificado TLS do servidor gRPC com SAN (`DNS:seu-dominio`) mantendo a mesma CA raiz e configura Nginx + SSL Let's Encrypt opcionalmente.
* **`[06]` / `[07]` Alterar Portas:** troca a porta padrão do Painel Web (`8080`) ou do servidor gRPC (`8443`), atualizando Nginx e UFW automaticamente.
* **`[08]` / `[09]` / `[10]` Credenciais, Logs e Desinstalação:** exibe URL e usuário (a senha só aparece se ainda for a inicial), monitora `/var/log/dtunnel-server.log` em tempo real e permite desinstalação limpa.
* **`[11]` Redefinir senha do painel:** gera uma nova senha aleatória e encerra todas as sessões (use se esqueceu a senha trocada no painel).

---

## Compilação e Assinatura do APK (`dtunnel-mod`)

### Opção 1: Direto pelo Painel Web (na própria VPS)
1. Na instalação pelo menu (`dtunnel` → opção `01`), responda **`S`** para instalar o ambiente de Build APK.
2. Envie o APK original para `/var/lib/dtunnel/apk-build/dtunnel-mod/apk/DTunnel_5.0.0.apk` (`chown dtunnel:dtunnel` no arquivo).
3. Preencha keystore (`.jks`), alias e **senha obrigatória** (`DT_APK_SIGNING_KEY_PASS`, sem valor padrão) em `/etc/dtunnel-apk-build.env` e reinicie o serviço.
4. No painel web, acesse **Build APK** e clique em **Gerar APK agora**.

### Opção 2: Manualmente em um PC Linux / WSL
```bash
cd DTUNNEL-Mod/dtunnel-mod
chmod +x sync_keys.sh make_mod.sh
./sync_keys.sh SEU_IP_OU_DOMINIO root
./make_mod.sh SEU_IP_OU_DOMINIO 8443
```
O APK final assinado será gerado em `dtunnel-mod/dist/dt_patched_signed.apk`.

---

## Segurança e Boas Práticas

* **Serviço sem root:** o `dtunnel-server` roda como o usuário de sistema `dtunnel`, com `NoNewPrivileges`, `ProtectSystem=strict` e `ProtectHome`. Dados em `/opt/dtunnel-server/data`; chaves do serviço e ambiente de build em `/var/lib/dtunnel`. A chave privada da CA fica só em `/root/secure/ca.key` (o serviço não tem acesso).
* **Painel atrás de HTTPS:** pelo menu `[05]`, após emitir o SSL, o painel passa a escutar apenas em `127.0.0.1` (`DT_PANEL_BIND`) e a porta dele é fechada no UFW. Sem isso o painel usa HTTP puro. O cookie de sessão recebe `Secure` automaticamente quando o acesso é por HTTPS.
* **Proteção de login:** 5 tentativas erradas bloqueiam o IP por 15 minutos (HTTP 429). Atrás do Cloudflare com proxy laranja o Nginx enxerga o IP da Cloudflare; nesse caso configure `real_ip` no Nginx.
* **Configurações são públicas no gRPC:** o app não se autentica, então qualquer cliente que alcance `host:porta` baixa todas as conexões, **incluindo usuário/senha/UUID preenchidos**. Use credenciais que possam ser públicas (ex.: contas de teste limitadas). O servidor limita a `DT_GRPC_RATE_LIMIT` requisições/min por IP (padrão 300; `0` desativa) para dificultar varredura em massa.
* **Senha da keystore:** só por ambiente (`env:`), nunca na linha de comando, e sem senha padrão embutida. O build recebe um ambiente mínimo (sem `DT_PANEL_PASS`).
* **Nunca envie chaves privadas para o GitHub:** arquivos `.pem`, `.key`, `.jks` e `.env` devem permanecer exclusivamente na VPS (`/var/lib/dtunnel/secure`, `/root/secure` e `/etc/`).
* **Altere a senha inicial do painel:** use o botão **Alterar senha** no rodapé do menu lateral do painel web logo após o primeiro acesso.
* **Logs:** `/var/log/dtunnel-server.log` é rotacionado semanalmente (ou a cada 10 MB) pelo logrotate.

### Atualizando uma instalação antiga
Rode a opção `[01]` do menu (ou `dtunnel-server/install.sh`). O instalador cria o usuário `dtunnel`, move `server.key`, a chave de assinatura das respostas e a keystore de `/root/secure` e o ambiente de build de `/root/apk-build` para `/var/lib/dtunnel`, e ajusta `/etc/dtunnel-*.env`. Se sua keystore antiga usava a senha padrão `dtunnel2026`, informe-a em `DT_APK_SIGNING_KEY_PASS` (ou troque-a com `keytool -storepasswd`).

O build reconhece chamadas gRPC forAddress(String, int) cujo host DTunnel e
porta estão em instruções literais consecutivas. Formatos diferentes exigem
análise do APK base. O build para quando esse padrão não aparece. Para validar
no celular, publique um perfil de teste com um nome único, atualize as
configurações no app e confirme que esse nome aparece.

### Base DTunnel 5.0.2 centralizado

O botão **Gerar APK** e o script `dtunnel-mod/make_mod.sh` aceitam a base Android
5.0.2 centralizada com SHA-256
`c1316d5125ad6edec821d3434504eb1555d04dddb50a031fa8da264f7ef8ee72`.
Envie essa base por SFTP para a pasta de APKs do compilador como
`DTunnel-5.0.2-centralizado.apk`. Em `/etc/dtunnel-apk-build.env`, ajuste
`DT_APK_ORIG` para o caminho absoluto desse arquivo e reinicie o serviço
`dtunnel-server`. Guarde o caminho anterior para voltar à base 5.0.0.

O compilador identifica essa edição pelo conteúdo, acrescenta o host, a porta
gRPC, a CA pública e a chave pública de resposta, e assina a saída com a
keystore da VPS. O cliente exige gRPC com TLS e consulta o método assinado
`GetMobileBundle`. Para atualizar uma instalação anterior, implante também
`dtunnel-server/src/server.js` e `dtunnel-server/protos/config.proto` desta
versão junto com `dtunnel-mod/make_mod.sh`. A simples troca do APK na VPS
com o compilador anterior não habilita essa integração.

### Atualizar uma VPS já instalada

No gerenciador, use **13 — Atualizar gerenciador, painel e compilador**.
A atualização usa a branch `main`. O comando abaixo oferece o mesmo fluxo
quando o menu instalado é anterior à opção 13. Execute como root.

```bash
curl -fsSL https://raw.githubusercontent.com/PhoenixxZ2023/DTUNNEL-MOD/main/atualizar.sh -o /tmp/dtunnel-atualizar.sh && bash /tmp/dtunnel-atualizar.sh
```

O serviço ativo faz uma breve pausa durante a troca. A atualização preserva
dados, certificados, configurações da VPS e bases APK. Ao concluir, informa o
commit e o diretório do backup. Em caso de falha na troca ou na inicialização,
tenta restaurar a versão anterior. Para testar uma branch, defina
`DTUNNEL_REF` ao executar o atualizador.
