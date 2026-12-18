// QML smoke test: loads the real UI (qml/Main.qml) in Qt, offscreen, against a stand-in Backend
// filled with the slices a real controller publishes, drives it through every page, overlay,
// floating window, Settings section and setup step (smoke.qml), and fails on any QML error:
// a TypeError or ReferenceError in a binding, a binding loop, an unknown type or property, a
// file that doesn't load.
//
//   node tools/qml-smoke/run.mjs                    the data a first start has (CI runs this)
//   node tools/qml-smoke/run.mjs --appdata <dir>    a copy of a data folder (<dir>\FluxIsland\…)
//   node tools/qml-smoke/run.mjs --keep             keep the work folder (it's printed)
//
// Needs Rust (for the slices: `cargo test … dump_slices_for_qml_sims`) and Qt (qml.exe from
// QT_DIR, or the newest Qt 6 mingw_64 under %USERPROFILE%\Qt or C:\Qt). Your own data folder is
// never read or written: APPDATA points at the work folder or the copy given.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '..', '..');
const args = process.argv.slice(2);
const keep = args.includes('--keep');
const appdataArg = args.includes('--appdata') ? path.resolve(args[args.indexOf('--appdata') + 1]) : null;

const work = fs.mkdtempSync(path.join(os.tmpdir(), 'fi-qml-smoke-'));
const fail = (msg) => { console.error(`qml-smoke: ${msg}`); if (keep) console.error(`work folder: ${work}`); process.exit(1); };

// ---- 1. the slices ---------------------------------------------------------------------------
const appdata = appdataArg || path.join(work, 'appdata');
fs.mkdirSync(path.join(appdata, 'FluxIsland'), { recursive: true });

// The example extensions (extensions/examples), installed and turned on, so their page, window and
// game are driven too. (A --appdata folder is a copy: it gets them as well.)
const exRoot = path.join(repo, 'extensions', 'examples');
const exIds = fs.existsSync(exRoot) ? fs.readdirSync(exRoot).filter((d) => fs.existsSync(path.join(exRoot, d, 'extension.json'))) : [];
for (const id of exIds) fs.cpSync(path.join(exRoot, id), path.join(appdata, 'FluxIsland', 'extensions', id), { recursive: true });
// the template (extensions/template, id my-extension) too, and one whose page can't be built (its
// error card is checked)
fs.cpSync(path.join(repo, 'extensions', 'template'), path.join(appdata, 'FluxIsland', 'extensions', 'my-extension'), { recursive: true });
exIds.push('my-extension');
{
  const dir = path.join(appdata, 'FluxIsland', 'extensions', 'broken-page');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'extension.json'), JSON.stringify({
    id: 'broken-page', name: 'Broken page', version: '0.0.1', api: 1, page: { file: 'Page.qml', label: 'Broken' },
  }));
  fs.writeFileSync(path.join(dir, 'Page.qml'), 'import QtQuick\nimport Flux\n\nExtPage {\n    Rectangle { colour: "red" }\n}\n');
  exIds.push('broken-page');
}
// one with a setting of every kind and style (its page in Settings builds each control)
{
  const dir = path.join(appdata, 'FluxIsland', 'extensions', 'all-settings');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'extension.json'), JSON.stringify({
    id: 'all-settings', name: 'All settings', version: '0.0.1', api: 1, icon: 'settings',
    tiles: [{ id: 'all-settings', label: 'All', opens: 'float' }], float: { file: 'Float.qml' },
    settings: [
      { group: 'Numbers', desc: 'Steppers, sliders, a box' },
      { key: 'count', type: 'int', default: 3, min: 1, max: 9, unit: 'x' },
      { key: 'level', type: 'int', style: 'slider', default: 40, min: 0, max: 100, unit: '%' },
      { key: 'ratio', type: 'number', default: 0.5 },
      { key: 'gain', type: 'number', style: 'slider', default: 1.5, min: 0, max: 3, step: 0.1 },
      { group: 'Choices' },
      { key: 'on', type: 'bool', default: true },
      { key: 'few', type: 'choice', choices: ['a', 'b'], show_if: 'on' },
      { key: 'many', type: 'choice', choices: ['one', 'two', 'three', 'four', { value: 'five', label: 'Number five' }], show_if: '!on' },
      { key: 'forced', type: 'choice', style: 'menu', choices: ['x', 'y'] },
      { group: 'Words and places' },
      { key: 'name', type: 'text', placeholder: 'a name' },
      { key: 'tint', type: 'color', default: '#7aa2f7' },
      { key: 'maybe', type: 'color', default: '' },
      { key: 'where', type: 'folder' },
      { key: 'sound', type: 'file', filter: 'Sounds | *.wav' },
      { key: 'tags', type: 'list', default: ['red', 'green'] },
    ],
  }));
  fs.writeFileSync(path.join(dir, 'Float.qml'), 'import QtQuick\nimport Flux\n\nExtFloat {}\n');
  exIds.push('all-settings');
}
{
  const sp = path.join(appdata, 'FluxIsland', 'settings.json');
  let s = {};
  try { s = JSON.parse(fs.readFileSync(sp, 'utf8').replace(/^﻿/, '')); } catch {}
  s.ExtLoad = [...new Set([...(s.ExtLoad || []), ...exIds])];
  fs.writeFileSync(sp, JSON.stringify(s, null, 2));
}
const slicesDir = path.join(work, 'slices');
console.log('qml-smoke: slices from a real controller…');
const dump = spawnSync('cargo', ['test', '--bin', 'FluxIsland', 'dump_slices_for_qml_sims', '--', '--ignored', '--quiet'], {
  cwd: repo,
  env: { ...process.env, FLUX_SIM_APPDATA: appdata, FLUX_SIM_OUT: slicesDir },
  stdio: ['ignore', 'inherit', 'inherit'],
  shell: false,
});
if (dump.status !== 0 || !fs.existsSync(path.join(slicesDir, 'island.json'))) fail('dumping the slices failed');

// ---- 2. the UI with a stand-in Backend -------------------------------------------------------
const sim = path.join(work, 'sim');
function copyQml(src, dst, depth) {
  fs.mkdirSync(dst, { recursive: true });
  for (const e of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, e.name), d = path.join(dst, e.name);
    if (e.isDirectory()) copyQml(s, d, depth + 1);
    else if (e.name.endsWith('.qml')) {
      // every file sees the stand-in: `import "<…>/mock"` after its first `import QtQuick`
      const rel = '../'.repeat(depth + 1) + 'mock';
      fs.writeFileSync(d, fs.readFileSync(s, 'utf8').replace(/^(import QtQuick\r?\n)/m, `$1import "${rel}"\n`));
    } else fs.copyFileSync(s, d);
  }
}
copyQml(path.join(repo, 'qml'), path.join(sim, 'qml'), 0);
fs.copyFileSync(path.join(here, 'smoke.qml'), path.join(sim, 'smoke.qml'));

const slice = (n) => { try { return fs.readFileSync(path.join(slicesDir, n + '.json'), 'utf8'); } catch { return '({})'; } };
const names = ['theme', 'settings', 'island', 'activeEvent', 'media', 'timer', 'todos', 'shelf', 'stats', 'ai',
  'games', 'launcher', 'wallpapers', 'windows', 'lyrics', 'calendar', 'notifications', 'extensions'];
// The bridge's API (cpp/qt_bridge.h): the slices, the cursor and visualizer properties, its
// signals, and its invokables (answering like an idle desktop would).
const mock = `pragma Singleton
import QtQuick
QtObject {
${names.map((n) => `    property var ${n}: ${slice(n)}`).join('\n')}
    property var islandOpen: ${slice('island_open')}
    property var islandClosed: ${slice('island')}
    // this version's notes, as the windows slice has them while Settings is open
    property var whatsNewSample: ${slice('whats_new')}
    property string appName: "Flux Island"
    property bool cursorInside: false
    property int cursorBubble: -1
    property var vizLevels: []
    property bool vizLive: false
    signal partyTriggered(int seed)
    signal miniPingTriggered(string colorHex)
    signal shakeTriggered()
    signal focusInputRequested(string target)
    signal settingsSearchRequested(string query)
    function dispatch(action, payload) {}
    function registerIslandWindow(w) {}
    function registerAuxWindow(kind, w) {}
    function prepareOverlayWindow(w) {}
    function raiseOverlayWindow(w) {}
    function cursorPos() { return Qt.point(0, 0) }
    function screenInfoAt(x, y) { return { x: 0, y: 0, w: 1920, h: 1080, workX: 0, workY: 0, workW: 1920, workH: 1040, leftOpen: false, rightOpen: false } }
    // two screens, the island on the first (Settings → Size & position lists them)
    property var islandScreen: ({ x: 0, y: 0, w: 1920, h: 1080, name: "Screen A", key: "Screen A", number: 1 })
    function screenList() { return [{ key: "Screen A", name: "Screen A", number: 1, w: 1920, h: 1080, primary: true, here: true }, { key: "Screen B", name: "Screen B", number: 2, w: 2560, h: 1440, primary: false, here: false }] }
    signal screensChanged()
    function setIslandInteractiveRect(x, y, w, h) {}
    function setIslandBubbleRect(i, x, y, w, h) {}
    function setKeyboardFocusAllowed(allow, activateNow) {}
    function startWindowDrag(w) {}
    function openContextMenu() {}
    function copyText(t) {}
    function reloadQml() {}
    function extState(id) { return ({}) }
    signal extStateChanged(string id)
    signal extMessage(string id, string name, var data)
    // each extension's log (in the bridge): a line of each level, so the log view draws them
    property var extLogs: ({})
    function extLog(id) { return extLogs[id] || [{ t: "12:00:00", level: "log", text: "Page.qml:3: hello" }, { t: "12:00:01", level: "warning", text: "helper: slow" }, { t: "12:00:02", level: "error", text: "Page.qml:9: TypeError: x is undefined" }] }
    function extLogErrors(id) { return 1 }
    function extLogAdd(id, level, text) { var l = extLog(id).concat([{ t: "12:00:03", level: level, text: text }]); var o = Object.assign({}, extLogs); o[id] = l; extLogs = o; extLogChanged(id) }
    function extLogClear(id) { var o = Object.assign({}, extLogs); o[id] = []; extLogs = o; extLogChanged(id) }
    function extLogText(id) { return "" }
    signal extLogChanged(string id)
}
`;
fs.mkdirSync(path.join(sim, 'mock'), { recursive: true });
fs.writeFileSync(path.join(sim, 'mock', 'Backend.qml'), mock);
fs.writeFileSync(path.join(sim, 'mock', 'qmldir'), 'singleton Backend 1.0 Backend.qml\n');

// ---- 3. Qt's qml.exe ---------------------------------------------------------------------------
function findQml() {
  const cands = [];
  if (process.env.QT_DIR) cands.push(path.join(process.env.QT_DIR, 'bin', 'qml.exe'));
  for (const root of [path.join(os.homedir(), 'Qt'), 'C:\\Qt']) {
    if (!fs.existsSync(root)) continue;
    const vers = fs.readdirSync(root).filter((d) => /^6\.\d+/.test(d))
      .sort((a, b) => b.localeCompare(a, undefined, { numeric: true }));
    for (const v of vers) cands.push(path.join(root, v, 'mingw_64', 'bin', 'qml.exe'));
  }
  return cands.find((p) => fs.existsSync(p));
}
const qml = findQml();
if (!qml) fail('qml.exe not found (set QT_DIR to Qt\\6.x\\mingw_64)');

// ---- 4. run it --------------------------------------------------------------------------------
console.log(`qml-smoke: ${path.relative(repo, path.join(repo, 'qml'))} with ${qml}`);
// (-I: `import Flux`, the extension SDK, as the app adds it)
const run = spawnSync(qml, ['-I', path.join(sim, 'qml', 'sdk'), path.join(sim, 'smoke.qml')], {
  cwd: sim,
  env: {
    ...process.env,
    APPDATA: appdata,
    QT_QPA_PLATFORM: 'offscreen',
    QT_FORCE_STDERR_LOGGING: '1',
    QT_QUICK_CONTROLS_STYLE: 'Basic',
  },
  encoding: 'utf8',
  timeout: 180000,
  maxBuffer: 64 * 1024 * 1024,
});
const log = (run.stderr || '') + (run.stdout || '');
fs.writeFileSync(path.join(work, 'qml.log'), log);

// ---- 5. what it said ----------------------------------------------------------------------------
const bad = [
  /\.qml:\d+(:\d+)?: .*(TypeError|ReferenceError|SyntaxError|RangeError)/,
  /Binding loop detected/,
  /Detected recursive rearrange/,
  /is not a type/,
  /Cannot assign|Unable to assign|Invalid property assignment/,
  /non-existent property|Cannot read property|is not a function|is not defined/,
  /failed to load component|Type .* unavailable|module ".*" is not installed/,
  /QQmlComponent: Component is not ready/,
  /SMOKE FAIL/,
];
const problems = [...new Set(log.split(/\r?\n/).filter((l) => bad.some((re) => re.test(l)))
  // the broken-page extension is broken on purpose (its error card is what's checked)
  .filter((l) => !/broken-page/.test(l))
  // file paths in the sim read as the repo's
  .map((l) => l.replace(/file:\/\/\/[^ ]*?\/sim\/qml\//g, 'qml/')))];
const done = /SMOKE done/.test(log);
const progress = log.split(/\r?\n/).filter((l) => l.includes('SMOKE ')).length;

if (problems.length) {
  console.error(`qml-smoke: ${problems.length} QML problem(s):`);
  for (const p of problems.slice(0, 60)) console.error('  ' + p);
}
if (!done) {
  console.error(`qml-smoke: the run didn't finish (${progress} steps, exit ${run.status}${run.error ? ', ' + run.error.message : ''})`);
  console.error(log.split(/\r?\n/).slice(-15).join('\n'));
}
if (problems.length || !done) fail('FAILED' + (keep ? '' : ' (run with --keep to keep the log)'));
console.log(`qml-smoke: OK (${progress} steps, no QML errors)`);
if (keep) console.log(`work folder: ${work}`);
else fs.rmSync(work, { recursive: true, force: true });
