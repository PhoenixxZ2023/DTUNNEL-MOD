const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PREVIEW_KEYS = new Set([
  'APP_LOGO',
  'APP_BACKGROUND_COLOR',
  'APP_NATIVE_BACKGROUND_COLOR',
  'APP_NATIVE_BACKGROUND_GRADIENT_START_COLOR',
  'APP_NATIVE_CARD_COLOR',
  'APP_NATIVE_MENU_CARD_COLOR',
  'APP_NATIVE_BUTTON_COLOR',
  'APP_NATIVE_TEXT_COLOR',
  'APP_NATIVE_MENU_ITEM_TITLE_COLOR',
  'APP_LAYOUT_WEBVIEW_ENABLED',
  'APP_LAYOUT_WEBVIEW',
  'APP_WEB_HOME_CONTENT',
  'APP_WEB_PAGE_CONTENT',
  'APP_WEB_VIEW',
]);

const linkKeys = ['APP_HOME_URL', 'APP_TERMS_URL'];

function withLinkFields(rows) {
  const missing = linkKeys.filter(key => !rows.some(row => row?.name === key));
  return [...rows, ...missing.map(name => ({ name, type: 'STRING', value: '' }))];
}

function validateLinks(rows) {
  for (const row of rows) {
    if (!linkKeys.includes(row?.name)) continue;
    const text = String(row.value ?? '').trim();
    if (!text) { row.value = ''; continue; }
    let url;
    try { url = new URL(text); } catch (_) {}
    if (!/^https?:\/\//i.test(text) || !url || !url.hostname || url.username || url.password || /[\\\s]/.test(text)) {
      throw new Error('Informe uma URL completa http:// ou https:// sem credenciais, ou deixe o campo vazio.');
    }
    row.value = url.href;
  }
  return rows;
}

class ThemeStore {
  constructor({ dataDir, templateAppConfigsFile }) {
    this.dataDir = dataDir;
    this.themesFile = path.join(dataDir, 'app_themes.json');
    this.activeFile = path.join(dataDir, 'app_configs.json');
    this.templateFile = templateAppConfigsFile;
    this._ensureInitialized();
  }

  _defaultConfigs() {
    try {
      if (this.templateFile && fs.existsSync(this.templateFile)) {
        const parsed = JSON.parse(fs.readFileSync(this.templateFile, 'utf8'));
        if (Array.isArray(parsed) && parsed.length) return parsed;
      }
    } catch (_) {}
    return [];
  }

  _ensureInitialized() {
    if (!fs.existsSync(this.themesFile)) {
      let initialConfigs = [];
      try {
        if (fs.existsSync(this.activeFile)) {
          const parsed = JSON.parse(fs.readFileSync(this.activeFile, 'utf8'));
          if (Array.isArray(parsed) && parsed.length) initialConfigs = parsed;
        }
      } catch (_) {}
      if (!initialConfigs.length) initialConfigs = this._defaultConfigs();

      const defaultTheme = {
        id: 'default',
        name: 'Tema Padrão',
        updatedAt: new Date().toISOString(),
        appConfigs: initialConfigs,
      };
      this._saveStore({ activeId: 'default', themes: [defaultTheme] });
      this._syncActiveFile(initialConfigs);
    }
  }

  _readStore() {
    this._ensureInitialized();
    const raw = JSON.parse(fs.readFileSync(this.themesFile, 'utf8'));
    if (!Array.isArray(raw.themes) || !raw.themes.length) {
      const fallback = {
        id: 'default',
        name: 'Tema Padrão',
        updatedAt: new Date().toISOString(),
        appConfigs: this._defaultConfigs(),
      };
      const store = { activeId: 'default', themes: [fallback] };
      this._saveStore(store);
      return store;
    }
    return raw;
  }

  _saveStore(store) {
    fs.writeFileSync(this.themesFile, JSON.stringify(store, null, 2) + '\n');
  }

  _syncActiveFile(appConfigs) {
    fs.writeFileSync(this.activeFile, JSON.stringify(appConfigs || [], null, 2) + '\n');
  }

  _buildPreview(appConfigs) {
    const preview = {};
    for (const item of appConfigs || []) {
      const name = String((item && item.name) || '').trim().toUpperCase();
      if (PREVIEW_KEYS.has(name)) {
        preview[name] = item.value;
      }
    }
    return preview;
  }

  list() {
    const store = this._readStore();
    const themes = store.themes.map((t) => ({
      id: t.id,
      name: t.name,
      active: t.id === store.activeId,
      updatedAt: t.updatedAt,
      preview: this._buildPreview(t.appConfigs),
    }));
    return { activeId: store.activeId, themes };
  }

  get(id) {
    const store = this._readStore();
    const theme = store.themes.find((t) => String(t.id) === String(id));
    if (!theme) return null;
    return {
      ...theme,
      appConfigs: withLinkFields(theme.appConfigs || []),
      active: theme.id === store.activeId,
      preview: this._buildPreview(theme.appConfigs),
    };
  }

  getActiveConfigs() {
    const store = this._readStore();
    const active = store.themes.find((t) => t.id === store.activeId) || store.themes[0];
    return active ? active.appConfigs : [];
  }

  create({ name, sourceId, appConfigs }) {
    const store = this._readStore();
    const cleanName = String(name || '').trim();
    if (!cleanName) throw new Error('Informe o nome do tema.');

    let baseConfigs = Array.isArray(appConfigs) ? JSON.parse(JSON.stringify(appConfigs)) : null;
    if (!baseConfigs && sourceId) {
      const src = store.themes.find((t) => String(t.id) === String(sourceId));
      if (src) baseConfigs = JSON.parse(JSON.stringify(src.appConfigs));
    }
    if (!baseConfigs) {
      const active = store.themes.find((t) => t.id === store.activeId) || store.themes[0];
      baseConfigs = active ? JSON.parse(JSON.stringify(active.appConfigs)) : this._defaultConfigs();
    }

    const id = 'theme-' + crypto.randomBytes(4).toString('hex');
    const created = {
      id,
      name: cleanName,
      updatedAt: new Date().toISOString(),
      appConfigs: validateLinks(baseConfigs),
    };
    store.themes.push(created);
    this._saveStore(store);
    return { ...created, active: false, preview: this._buildPreview(created.appConfigs) };
  }

  update(id, { name, appConfigs }) {
    const store = this._readStore();
    const theme = store.themes.find((t) => String(t.id) === String(id));
    if (!theme) throw new Error('Tema não encontrado.');

    if (typeof name === 'string' && name.trim()) {
      theme.name = name.trim();
    }
    if (Array.isArray(appConfigs)) {
      theme.appConfigs = validateLinks(appConfigs);
    }
    theme.updatedAt = new Date().toISOString();
    this._saveStore(store);

    if (theme.id === store.activeId) {
      this._syncActiveFile(theme.appConfigs);
    }
    return { ...theme, active: theme.id === store.activeId, preview: this._buildPreview(theme.appConfigs) };
  }

  activate(id) {
    const store = this._readStore();
    const theme = store.themes.find((t) => String(t.id) === String(id));
    if (!theme) throw new Error('Tema não encontrado.');
    store.activeId = theme.id;
    this._saveStore(store);
    this._syncActiveFile(theme.appConfigs);
    return this.list();
  }

  remove(id) {
    const store = this._readStore();
    if (String(id) === String(store.activeId)) {
      throw new Error('Não é possível excluir o tema ativo no APK.');
    }
    const idx = store.themes.findIndex((t) => String(t.id) === String(id));
    if (idx < 0) throw new Error('Tema não encontrado.');
    store.themes.splice(idx, 1);
    this._saveStore(store);
  }
}

module.exports = { ThemeStore };
