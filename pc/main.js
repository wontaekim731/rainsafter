// QLEAR PC — 학원 PC에서 창 없이 문제집 폴더를 읽는 작은 프로그램 (Windows 알림 영역 아이콘)
// · 숨은 창에 문제 은행 엔진(github.io bank.html?in=pc)을 띄우고, 고른 폴더의 PDF를 넘겨 자르기·정답·유형을 붙인다
// · 시험판(start.html, Edge)은 http://127.0.0.1:47821 로 진행 상황과 잘라 낸 문제를 받아 본다. 파일은 이 PC 밖으로 나가지 않는다
const { app, BrowserWindow, Tray, Menu, dialog, shell, ipcMain, powerSaveBlocker, nativeImage, session } = require('electron');
const http = require('http');
const fs = require('fs');
const path = require('path');

const BASE = process.env.QLEAR_BASE || 'https://wontaekim731.github.io/rainsafter/';   // 시험용으로만 바꿈
const ORIGIN = new URL(BASE).origin;
const BANK_URL = BASE + 'bank.html?in=pc';
const TRIAL_URL = BASE + 'start.html';
const PORT = 47821;

if (!app.requestSingleInstanceLock()) { app.quit(); }
app.commandLine.appendSwitch('disable-renderer-backgrounding');
app.commandLine.appendSwitch('disable-background-timer-throttling');

const CFG_FILE = () => path.join(app.getPath('userData'), 'settings.json');
let cfg = { folder: '', autoStart: true };
function loadCfg() { try { cfg = Object.assign(cfg, JSON.parse(fs.readFileSync(CFG_FILE(), 'utf8'))); } catch (e) {} }
function saveCfg() { try { fs.mkdirSync(path.dirname(CFG_FILE()), { recursive: true }); fs.writeFileSync(CFG_FILE(), JSON.stringify(cfg, null, 1)); } catch (e) {} }

let win = null, tray = null, status = null, ready = false, blocker = -1, watcher = null, watchT = null, lastErr = '';

function stateText() {
  if (!cfg.folder) return '문제집 폴더를 골라 주세요';
  if (!ready) return lastErr || '엔진 여는 중…';
  const s = status || {};
  if (!s.loaded) return '엔진 여는 중…';
  if (s.busy || s.cls) return '읽는 중 · 문제 ' + (s.items || 0) + ' · 유형 ' + (s.eng || 0);
  return '다 읽음 · 문제 ' + (s.items || 0) + ' · 정답 ' + (s.keys || 0) + ' · 유형 ' + (s.eng || 0);
}
function refreshTray() {
  if (!tray) return;
  tray.setToolTip('QLEAR PC · ' + stateText());
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: stateText(), enabled: false },
    { label: cfg.folder ? '폴더: ' + cfg.folder : '폴더 없음', enabled: false },
    { type: 'separator' },
    { label: '시험판 열기 (결과 보기)', click: () => shell.openExternal(TRIAL_URL) },
    { label: '문제집 폴더 고르기…', click: () => pickFolder() },
    { label: '폴더 다시 읽기', enabled: !!cfg.folder, click: () => startRead() },
    { type: 'separator' },
    { label: 'Windows 켤 때 자동 실행', type: 'checkbox', checked: !!cfg.autoStart, click: m => { cfg.autoStart = m.checked; saveCfg(); applyLogin(); } },
    { label: '끝내기', click: () => { app.isQuitting = true; app.quit(); } }
  ]));
}
function applyLogin() { try { app.setLoginItemSettings({ openAtLogin: !!cfg.autoStart, args: ['--hidden'] }); } catch (e) {} }

function keepAwake(on) {
  if (on && blocker < 0) blocker = powerSaveBlocker.start('prevent-app-suspension');
  if (!on && blocker >= 0) { try { powerSaveBlocker.stop(blocker); } catch (e) {} blocker = -1; }
}

function createEngine() {
  win = new BrowserWindow({
    show: false, width: 1200, height: 900,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: false, nodeIntegration: false, sandbox: false, backgroundThrottling: false }
  });
  if (process.env.QLEAR_DEBUG) win.webContents.on('console-message', (e, lv, msg) => console.log('[page]', String(msg).slice(0, 200)));
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (e, url) => { if (!url.startsWith(BASE)) e.preventDefault(); });
  win.webContents.on('did-fail-load', (e, code, desc) => { ready = false; lastErr = '인터넷 연결을 기다리는 중 (' + desc + ')'; refreshTray(); setTimeout(() => win && win.loadURL(BANK_URL + '&t=' + Date.now()), 30000); });
  win.webContents.on('render-process-gone', () => { ready = false; setTimeout(() => win && win.loadURL(BANK_URL + '&t=' + Date.now()), 5000); });
  win.webContents.on('did-finish-load', () => { ready = true; lastErr = ''; refreshTray(); });
  win.on('close', e => { if (!app.isQuitting) { e.preventDefault(); win.hide(); } });
  // 문제 은행 페이지의 오프라인용 서비스 워커가 숨은 창에서는 두 번째 실행부터 페이지를 멈추게 해서, 켤 때마다 지우고 연다
  session.defaultSession.clearStorageData({ storages: ['serviceworkers', 'cachestorage'] }).catch(() => {}).then(() => win.loadURL(BANK_URL + '&t=' + Date.now()));
}

let startPending = false;
async function startRead() {
  if (!cfg.folder || !win) return 0;
  if (!(status && status.loaded)) { startPending = true; return 0; }
  startPending = false;
  try { return await win.webContents.executeJavaScript('window.QLEAR_PC_START(' + JSON.stringify(cfg.folder) + ')'); } catch (e) { return -1; }
}
function watchFolder() {
  if (watcher) { try { watcher.close(); } catch (e) {} watcher = null; }
  if (!cfg.folder) return;
  try {
    watcher = fs.watch(cfg.folder, { recursive: true }, (ev, name) => {
      if (!name || !/\.pdf$/i.test(String(name))) return;
      clearTimeout(watchT); watchT = setTimeout(() => startRead(), 8000);   // 새 PDF가 다 복사될 때까지 잠깐 기다렸다가
    });
  } catch (e) {}
}
async function pickFolder() {
  const r = await dialog.showOpenDialog({ title: '문제집이 든 폴더 고르기', properties: ['openDirectory'] });
  if (r.canceled || !r.filePaths[0]) return '';
  cfg.folder = r.filePaths[0]; saveCfg(); watchFolder(); refreshTray(); startRead();
  return cfg.folder;
}

ipcMain.on('qlear-status', (e, d) => {
  const was = status; status = d;
  keepAwake(!!(d && (d.busy || d.cls)));
  if (d && d.loaded && startPending) startRead();
  if (!was || was.loaded !== d.loaded || was.busy !== d.busy || was.items !== d.items) refreshTray();
});

// ── 시험판(Edge)과 이야기하는 작은 서버: 127.0.0.1 에서만 열림 ──
function cors(req, res) {
  const o = req.headers.origin || '';
  res.setHeader('Access-Control-Allow-Origin', o === ORIGIN || /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(o) ? o : ORIGIN);
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  res.setHeader('Access-Control-Allow-Private-Network', 'true');
  res.setHeader('Vary', 'Origin');
}
function body(req) { return new Promise(ok => { let b = ''; req.on('data', c => { b += c; if (b.length > 1e6) req.destroy(); }); req.on('end', () => { try { ok(JSON.parse(b || '{}')); } catch (e) { ok({}); } }); }); }
function json(res, code, o) { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' }); res.end(JSON.stringify(o)); }
const ALLOWED = new Set(['qlbank-reset', 'qlbank-delbook', 'qlbank-reread', 'qlbank-retry']);
http.createServer(async (req, res) => {
  cors(req, res);
  const o = req.headers.origin || '';
  if (o && o !== ORIGIN && !/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(o)) return json(res, 403, { error: 'origin' });
  if (req.method === 'OPTIONS') { res.writeHead(204); return res.end(); }
  const u = new URL(req.url, 'http://127.0.0.1');
  try {
    if (u.pathname === '/status') return json(res, 200, Object.assign({}, status || {}, { pc: { version: app.getVersion(), folder: cfg.folder, ready, err: lastErr } }));
    if (u.pathname === '/items') { const L = ready ? await win.webContents.executeJavaScript('window.QLBANK_ITEMS ? QLBANK_ITEMS() : []') : []; return json(res, 200, L); }
    if (u.pathname === '/pick' && req.method === 'POST') { const f = await pickFolder(); return json(res, 200, { folder: f }); }
    if (u.pathname === '/rescan' && req.method === 'POST') { const n = await startRead(); return json(res, 200, { files: n }); }
    if (u.pathname === '/msg' && req.method === 'POST') {
      const m = await body(req);
      if (!m || !ALLOWED.has(m.type)) return json(res, 400, { error: 'type' });
      if (m.type === 'qlbank-reset') { cfg.folder = ''; saveCfg(); watchFolder(); refreshTray(); }
      await win.webContents.executeJavaScript('window.QLBANK_MSG(' + JSON.stringify({ type: m.type, name: m.name ? String(m.name) : undefined }) + ')');
      if (m.type === 'qlbank-reread') setTimeout(() => startRead(), 1500);
      return json(res, 200, { ok: true });
    }
    json(res, 404, { error: 'not found' });
  } catch (e) { json(res, 500, { error: String(e && e.message || e) }); }
}).on('error', e => { lastErr = '연결 문(' + PORT + ')을 열지 못했어요: ' + e.code; refreshTray(); }).listen(PORT, '127.0.0.1');

app.on('second-instance', () => shell.openExternal(TRIAL_URL));
app.on('window-all-closed', e => { /* 알림 영역에 남아 계속 읽음 */ });
app.whenReady().then(() => {
  loadCfg(); applyLogin();
  session.defaultSession.setPermissionRequestHandler((wc, perm, cb) => cb(false));
  tray = new Tray(nativeImage.createFromPath(path.join(__dirname, 'icon.png')).resize({ width: 16, height: 16 }));
  tray.on('click', () => tray.popUpContextMenu());
  tray.on('double-click', () => shell.openExternal(TRIAL_URL));
  refreshTray(); createEngine(); watchFolder();
  if (cfg.folder) startPending = true;
  if (!process.argv.includes('--hidden')) {
    if (!cfg.folder) setTimeout(() => pickFolder(), 800);
    else shell.openExternal(TRIAL_URL);
  }
});
