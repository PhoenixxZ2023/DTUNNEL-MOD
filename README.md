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
│   ├── install.sh               # Instalador do serviço systemd, TLS e chaves ECDSA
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
* **`[08]` / `[09]` / `[10]` Credenciais, Logs e Desinstalação:** exibe URL, usuário e senha, monitora `/var/log/dtunnel-server.log` em tempo real e permite desinstalação limpa.

---

## Compilação e Assinatura do APK (`dtunnel-mod`)

### Opção 1: Direto pelo Painel Web (na própria VPS)
1. Na instalação pelo menu (`dtunnel` → opção `01`), responda **`S`** para instalar o ambiente de Build APK.
2. Envie o APK original para `/root/apk-build/dtunnel-mod/apk/DTunnel_5.0.0.apk`.
3. Preencha sua keystore (`.jks`), alias e senha em `/etc/dtunnel-apk-build.env`.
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

* **Nunca envie chaves privadas para o GitHub:** arquivos `.pem`, `.key`, `.jks` e `.env` devem permanecer exclusivamente na VPS (`/root/secure` e `/etc/`).
* **Altere a senha inicial do painel:** use o botão **Alterar senha** no rodapé do menu lateral do painel web logo após o primeiro acesso.

O build reconhece chamadas gRPC forAddress(String, int) cujo host DTunnel e
porta estão em instruções literais consecutivas. Formatos diferentes exigem
análise do APK base. O build para quando esse padrão não aparece. Para validar
no celular, publique um perfil de teste com um nome único, atualize as
configurações no app e confirme que esse nome aparece.
