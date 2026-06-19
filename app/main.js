'use strict';
const { app, BrowserWindow, ipcMain, dialog, shell, Menu } = require('electron');
const path = require('path');
const fs = require('fs');

const tools = require('./lib/tools');
const dbc = require('./lib/dbc');
const blp = require('./lib/blp');
const db = require('./lib/db');
const scaffold = require('./lib/scaffold');
const build = require('./lib/build');
const blender = require('./lib/blender');
const soap = require('./lib/soap');
const blpDecode = require('./lib/blp-decode');

const CONFIG_PATH = path.join(__dirname, '..', 'config', 'forge.config.json');
let win = null;

function loadConfig() {
  try { return JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8')); }
  catch { return {}; }
}
function saveConfig(cfg) {
  fs.writeFileSync(CONFIG_PATH, JSON.stringify(cfg, null, 2));
  return true;
}

function createWindow() {
  win = new BrowserWindow({
    width: 1380, height: 880, minWidth: 1000, minHeight: 640,
    backgroundColor: '#0e0f13',
    title: 'AzerothForge',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  win.loadFile(path.join(__dirname, 'src', 'index.html'));
  if (process.argv.includes('--dev')) win.webContents.openDevTools({ mode: 'detach' });
  Menu.setApplicationMenu(buildMenu());
}

function buildMenu() {
  return Menu.buildFromTemplate([
    { label: 'File', submenu: [
      { label: 'Reload', accelerator: 'CmdOrCtrl+R', click: () => win && win.reload() },
      { type: 'separator' },
      { role: 'quit' },
    ]},
    { label: 'View', submenu: [
      { role: 'toggleDevTools' }, { role: 'resetZoom' }, { role: 'zoomIn' }, { role: 'zoomOut' },
    ]},
    { label: 'Help', submenu: [
      { label: 'Docs folder', click: () => shell.openPath(path.join(__dirname, '..', 'docs')) },
      { label: 'Project on disk', click: () => { const c = loadConfig(); if (c.projectRoot) shell.openPath(c.projectRoot); } },
    ]},
  ]);
}

// ---------------- IPC ----------------
const QUESTS_DIR = path.join(__dirname, '..', 'learn', 'quests');
ipcMain.handle('quests:list', () => {
  try {
    return fs.readdirSync(QUESTS_DIR).filter(f => f.endsWith('.json')).sort().map(f => {
      try { const q = JSON.parse(fs.readFileSync(path.join(QUESTS_DIR, f), 'utf8')); q.lesson = q.lesson || f.replace(/\.json$/, ''); return q; }
      catch { return null; }
    }).filter(Boolean);
  } catch { return []; }
});

ipcMain.handle('config:get', () => loadConfig());
ipcMain.handle('config:save', (_e, cfg) => saveConfig(cfg));

ipcMain.handle('tools:detect', () => tools.detect(loadConfig()));

ipcMain.handle('dialog:open', async (_e, opts) => {
  const r = await dialog.showOpenDialog(win, opts || { properties: ['openFile'] });
  return r.canceled ? null : r.filePaths;
});
ipcMain.handle('dialog:save', async (_e, opts) => {
  const r = await dialog.showSaveDialog(win, opts || {});
  return r.canceled ? null : r.filePath;
});

ipcMain.handle('blp:convert', (_e, { input, output }) => {
  const c = loadConfig();
  const conv = (c.tools && c.tools.blpConverter) || (tools.detect(c).blpConverter || {}).path;
  return blp.convert(conv, input, output);
});

ipcMain.handle('blp:decode', (_e, { file }) => {
  try { return { ok: true, data: blpDecode.decode(file) }; }
  catch (e) { return { ok: false, error: e.message }; }
});
ipcMain.handle('image:dataurl', (_e, { file }) => {
  try {
    const ext = path.extname(file).slice(1).toLowerCase();
    const mime = ext === 'jpg' ? 'jpeg' : ext;
    return { ok: true, dataUrl: `data:image/${mime};base64,` + fs.readFileSync(file).toString('base64') };
  } catch (e) { return { ok: false, error: e.message }; }
});

ipcMain.handle('dbc:read', (_e, { file, schema }) => {
  try { return { ok: true, data: dbc.readDBC(file, schema) }; }
  catch (e) { return { ok: false, error: e.message }; }
});
ipcMain.handle('dbc:schemas', () => dbc.knownSchemas());
ipcMain.handle('dbc:save', (_e, { file, schema, rows }) => {
  try { return { ok: true, data: dbc.saveDBC(file, schema, rows) }; }
  catch (e) { return { ok: false, error: e.message }; }
});

ipcMain.handle('soap:exec', (_e, { command }) => soap.exec(loadConfig().soap, command));

ipcMain.handle('db:test', () => db.testConnection(loadConfig().db));
ipcMain.handle('db:query', (_e, { which, sql, params }) => db.query(loadConfig().db, which, sql, params));
ipcMain.handle('db:creatures', (_e, { search }) => db.listCreatures(loadConfig().db, search));
ipcMain.handle('db:items', (_e, { search }) => db.listItems(loadConfig().db, search));
ipcMain.handle('db:preview', (_e, { table, updates }) => db.previewUpdates(table, updates));
ipcMain.handle('db:apply', (_e, { table, updates }) => db.applyUpdates(loadConfig().db, table, updates));
ipcMain.handle('db:script', (_e, { which, sql }) => db.runScript(loadConfig().db, which, sql));

ipcMain.handle('scaffold:generate', (_e, { kind, opts }) => {
  const c = loadConfig();
  return scaffold.generate(kind, opts, c.core || 'AC', c.projectRoot);
});

ipcMain.handle('build:run', async (e) => {
  const c = loadConfig();
  return build.runBuild(c.projectRoot, (chunk) => e.sender.send('build:data', chunk));
});

ipcMain.handle('blender:info', async () => {
  const c = loadConfig();
  const bpath = (c.tools && c.tools.blender) || (tools.detect(c).blender || {}).path;
  return blender.headless(bpath, 'info', '', '');
});
ipcMain.handle('blender:launch', async (_e, { blendFile, runBridge } = {}) => {
  const c = loadConfig();
  const bpath = (c.tools && c.tools.blender) || (tools.detect(c).blender || {}).path;
  return blender.launch(bpath, { blendFile, runBridge });
});

ipcMain.handle('tool:launch', async (_e, { which }) => {
  const c = loadConfig();
  const detected = tools.detect(c);
  const p = (c.tools && c.tools[which]) || (detected[which] || {}).path;
  if (!p) return { ok: false, error: `${which} not found. Set its path in the Tools panel.` };
  const err = await shell.openPath(p);
  return err ? { ok: false, error: err } : { ok: true };
});

ipcMain.handle('project:tree', (_e, { root, max = 600 }) => {
  const base = root || loadConfig().projectRoot;
  const out = [];
  (function walk(dir, depth) {
    if (depth < 0 || out.length > max) return;
    let entries; try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
    for (const en of entries) {
      if (/node_modules|\.git|\.build-cache/i.test(en.name)) continue;
      const full = path.join(dir, en.name);
      out.push({ path: full, name: en.name, dir: en.isDirectory(), rel: path.relative(base, full) });
      if (en.isDirectory()) walk(full, depth - 1);
    }
  })(base, 4);
  return { base, entries: out };
});

ipcMain.handle('file:read', (_e, { file }) => {
  try { return { ok: true, text: fs.readFileSync(file, 'utf8') }; }
  catch (e) { return { ok: false, error: e.message }; }
});
ipcMain.handle('file:write', (_e, { file, text }) => {
  try { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); return { ok: true }; }
  catch (e) { return { ok: false, error: e.message }; }
});

app.whenReady().then(createWindow);
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
