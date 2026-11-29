# DTUNNEL-Mod

Servidor gRPC completo, Painel Administrativo Web e automação de patch/assinatura de APK para o cliente nativo **DTunnel**.

Repositório oficial: [`PhoenixxZ2023/DTUNNEL-Mod`](https://github.com/PhoenixxZ2023/DTUNNEL-Mod)

---

## Estrutura do Repositório

```text
DTUNNEL-Mod/
├── dtunnel-server/              # Servidor gRPC + Painel Administrativo Web (Node.js)
│   ├── install.sh               # Instalador automatizado para Ubuntu/Debian (systemd + TLS + chaves)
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

## Instalação Rápida na VPS (Ubuntu / Debian)

1. **Clone o repositório na VPS:**
   ```bash
   git clone https://github.com/PhoenixxZ2023/DTUNNEL-Mod.git
   cd DTUNNEL-Mod/dtunnel-server
   chmod +x install.sh
   ```

2. **Execute o instalador informando o IP ou domínio da VPS, a porta gRPC e a porta do painel:**
   ```bash
   sudo ./install.sh SEU_IP_OU_DOMINIO 8443 8080
   ```
   > Se nenhum argumento for informado, o script detecta o IPv4 público automaticamente e utiliza as portas padrão **`8443`** (gRPC TLS) e **`8080`** (Painel Web).

3. **Libere as portas no firewall da VPS (UFW / Firewalld / Painel Cloud):**
   * `8443/tcp` — Comunicação gRPC TLS entre o aplicativo Android e o servidor.
   * `8080/tcp` — Acesso ao Painel Administrativo Web.

4. **Acesse o Painel Web:**
   * Ao final da instalação, o terminal exibirá a URL do painel, o usuário (`admin`) e a senha gerada aleatoriamente (salva em `/etc/dtunnel-server.env`).

---

## Compilação e Assinatura do APK (`dtunnel-mod`)

### Opção 1: Direto pelo Painel Web (na própria VPS)
1. Instale na VPS as dependências de build Android (`openjdk-17-jdk`, `apktool`, `zipalign`, `apksigner`, `python3`).
2. Copie o APK original para `/root/apk-build/dtunnel-mod/apk/DTunnel_5.0.0.apk` e os arquivos de `dtunnel-mod/` para `/root/apk-build/dtunnel-mod/`.
3. Edite `/etc/dtunnel-apk-build.env` com o caminho da sua keystore (`.jks`), alias e senha.
4. No painel web, abra a aba **Build APK** e clique em **Gerar APK agora**.

### Opção 2: Manualmente em um PC Linux / WSL
1. Sincronize as chaves públicas geradas na VPS (`ca.pem` e `server_reply_key.json`):
   ```bash
   cd DTUNNEL-Mod/dtunnel-mod
   chmod +x sync_keys.sh make_mod.sh
   ./sync_keys.sh SEU_IP_OU_DOMINIO root
   ```
2. Coloque o APK original em `dtunnel-mod/apk/DTunnel_5.0.0.apk` e execute o build:
   ```bash
   ./make_mod.sh SEU_IP_OU_DOMINIO 8443
   ```
3. O APK final assinado será gerado em `dtunnel-mod/dist/dt_patched_signed.apk`.

---

## Gerenciamento do Serviço na VPS

```bash
# Verificar status do servidor gRPC e Painel Web
sudo systemctl status dtunnel-server

# Reiniciar após alterações manuais em /etc/dtunnel-server.env
sudo systemctl restart dtunnel-server

# Acompanhar logs em tempo real
tail -f /var/log/dtunnel-server.log
```

---

## Segurança e Boas Práticas

* **Nunca envie chaves privadas para o GitHub:** arquivos `.pem`, `.key`, `.jks` e `.env` devem permanecer exclusivamente na VPS (`/root/secure` e `/etc/`).
* **Altere a senha inicial do painel:** use o botão **Alterar senha** no rodapé do menu lateral do painel web logo após o primeiro acesso.
