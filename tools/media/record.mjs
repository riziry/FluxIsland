// Records the take the README media are made from:
//   node tools/media/record.mjs <work folder>
//
// Starts a demo instance of the release build (target\release\FluxIsland.exe) with a throwaway
// data folder, a made-up user and to-dos, the demo song, and FLUX_DEBUG=1 (which allows --ipc record
// and snap), at 2x scale. It plays the storyboard in jobs.mjs while the island records itself
// (--ipc record: the island window only, rendered offscreen, so nothing else on the screen gets in),
// then snaps the pages and states it passes too quickly, a few themes, and Settings at 1.5x. Your own island has to be closed first: only one
// runs at a time.
//
// Nothing from this PC shows up: the demo profile turns off app notifications, clipboard, privacy,
// network and Bluetooth notes, the file index, weather, reminders and update checks; FLUX_DEMO_MEDIA
// replaces the media sessions (and the audio visualizer) with two made-up songs that bring their own
// lyrics; the calendar, the to-dos and the notification center hold made-up entries dated around
// today, and the Shelf gets a few generated pictures. Three of the example extensions are on
// (extensions/examples: Habits with a few days ticked, Comet, Snake), as someone would have them.
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { STORYBOARD, TAKE_SECONDS } from './jobs.mjs';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const EXE = process.env.FLUX_EXE || path.join(REPO, 'target', 'release', 'FluxIsland.exe');
const work = path.resolve(process.argv[2] || '');
if (!process.argv[2]) { console.error('usage: node tools/media/record.mjs <work folder>'); process.exit(2); }
if (!fs.existsSync(EXE)) { console.error(`${EXE} not found: build the release first (cargo build --release).`); process.exit(2); }
const running = spawnSync('tasklist', ['/FI', 'IMAGENAME eq FluxIsland.exe', '/NH'], { encoding: 'utf8' }).stdout || '';
if (/FluxIsland\.exe/i.test(running)) { console.error('The island is running. Quit it first (tray icon → Quit, or FluxIsland.exe --ipc quit): the demo needs to be the only one.'); process.exit(2); }

const sleep = (s) => new Promise(r => setTimeout(r, s * 1000));
const ipc = (...args) => spawnSync(EXE, ['--ipc', ...args], { stdio: 'ignore' });
const pauseFlag = path.join(work, 'pause.flag');
const appdata = path.join(work, 'appdata');

// the demo profile
const data = path.join(appdata, 'FluxIsland');
fs.rmSync(appdata, { recursive: true, force: true });
fs.mkdirSync(data, { recursive: true });
const EXTENSIONS = ['habits', 'comet', 'snake'];
fs.writeFileSync(path.join(data, 'settings.json'), JSON.stringify({ SetupDone: true, UserName: 'Sam', AutoCheckUpdates: false, ExtLoad: EXTENSIONS }));
for (const id of EXTENSIONS) fs.cpSync(path.join(REPO, 'extensions', 'examples', id), path.join(data, 'extensions', id), { recursive: true });
const ticks = (minutesAgo) => (Date.now() - minutesAgo * 60000) * 10000 + 621355968000000000; // .NET ticks
// dates around today, written as the app stores them ("2026-12-07", "15:00")
const pad2 = (n) => String(n).padStart(2, '0');
const day = (offset) => { const d = new Date(); d.setDate(d.getDate() + offset); return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`; };
const inHours = (h) => {
  const d = new Date(Date.now() + h * 3600000);
  return { date: `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`, time: `${pad2(d.getHours())}:${pad2(Math.floor(d.getMinutes() / 15) * 15)}` };
};
const monday = (() => { const d = new Date(); return -((d.getDay() + 6) % 7); })();
// Habits: the last few days ticked (its `ext.store`)
fs.mkdirSync(path.join(data, 'extension-data'), { recursive: true });
fs.writeFileSync(path.join(data, 'extension-data', 'habits.json'), JSON.stringify({ done: {
  [day(0)]: ['Water', 'Read'], [day(-1)]: ['Water', 'Walk', 'Read'], [day(-2)]: ['Water', 'Walk'],
  [day(-3)]: ['Water'], [day(-4)]: ['Water', 'Read'], [day(-5)]: ['Walk'],
} }));
fs.writeFileSync(path.join(data, 'todos.json'), JSON.stringify([
  { Text: 'Finish the launch deck', Done: false, Created: ticks(300) },
  { Text: 'Reply to Maya about Friday', Done: false, Created: ticks(240), Due: day(0) },
  { Text: 'Pay rent', Done: false, Created: ticks(220), Due: day(1) },
  { Text: 'Renew the passport', Done: false, Created: ticks(200), Due: day(3) },
  { Text: 'Water the plants', Done: true, Created: ticks(500) },
  { Text: 'Back up photos', Done: true, Created: ticks(600) },
], null, 2));
// the calendar: a repeating stand-up, something later today, and the rest of the week
const review = inHours(2.5);
const ev = (n, title, date, time, repeat = '') => ({ Id: `e${ticks(1000 + n)}`, Title: title, Date: date, Time: time, Repeat: repeat, Created: ticks(1000 + n) });
fs.writeFileSync(path.join(data, 'schedule.json'), JSON.stringify({ Items: [
  ev(1, 'Team stand-up', day(monday), '09:30', 'weekdays'),
  ev(2, 'Design review', review.date, review.time),
  ev(3, 'Lunch with Maya', day(1), '12:30'),
  ev(4, 'Dentist', day(2), '15:00'),
  ev(5, 'Gym', day(monday + 3), '07:00', 'weekly'),
  ev(6, 'Mom’s birthday', day(4), '', 'yearly'),
  ev(7, 'Flight to Lisbon', day(5), '08:10'),
], Reminded: [] }, null, 2));
// the notification center: what came in today (no app icons: those would be real apps' logos)
const ago = (min) => Math.floor(Date.now() / 1000) - min * 60;
fs.writeFileSync(path.join(data, 'notifications.json'), JSON.stringify([
  { Id: 6, Kind: 'app', App: 'Discord', Aumid: 'demo.discord', Title: 'Alex', Body: 'Are we still on for coffee at 4?', Time: ago(3), Read: false, Icon: '' },
  { Id: 5, Kind: 'app', App: 'WhatsApp', Aumid: 'demo.whatsapp', Title: 'Maya', Body: 'Friday works! I booked the table for 7.', Time: ago(18), Read: false, Icon: '' },
  { Id: 4, Kind: 'reminder', App: 'Calendar', Aumid: '', Title: 'Team stand-up', Body: 'In 10 min · 9:30 AM', Time: ago(95), Read: true, Icon: '' },
  { Id: 3, Kind: 'app', App: 'Outlook', Aumid: 'demo.outlook', Title: 'Jordan Lee', Body: 'Launch deck: two small notes on slide 6', Time: ago(140), Read: true, Icon: '' },
  { Id: 2, Kind: 'app', App: 'GitHub', Aumid: 'demo.github', Title: 'Build passed', Body: 'flux-island · main · all 121 checks green', Time: ago(210), Read: true, Icon: '' },
  { Id: 1, Kind: 'app', App: 'Spotify', Aumid: 'demo.spotify', Title: 'New release', Body: 'Neon Harbor just released “Midnight Avenue”', Time: ago(380), Read: true, Icon: '' },
], null, 2));
// a few files for the Shelf: generated pictures and a note
const filesDir = path.join(work, 'demo-files');
fs.rmSync(filesDir, { recursive: true, force: true });
fs.mkdirSync(filesDir, { recursive: true });
function png(w, h, pixel) {
  const row = w * 3 + 1, raw = Buffer.alloc(row * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set(pixel(x / (w - 1), y / (h - 1)), y * row + 1 + x * 3);
  const chunk = (type, body) => { const t = Buffer.concat([Buffer.from(type), body]); const out = Buffer.alloc(8 + body.length + 4); out.writeUInt32BE(body.length, 0); t.copy(out, 4); out.writeUInt32BE(zlib.crc32(t) >>> 0, 8 + body.length); return out; };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}
const mix = (a, b, k) => a.map((v, i) => Math.round(v + (b[i] - v) * Math.max(0, Math.min(1, k))));
fs.writeFileSync(path.join(filesDir, 'Dunes at dusk.png'), png(640, 400, (u, v) => {
  const sky = mix([250, 176, 120], [120, 84, 170], v * 1.6);
  return v > 0.62 + 0.08 * Math.sin(u * 5.2) ? mix([196, 120, 84], [96, 52, 48], (v - 0.6) * 2.4) : sky;
}));
fs.writeFileSync(path.join(filesDir, 'Lake at dawn.png'), png(640, 400, (u, v) => {
  const sky = mix([196, 222, 240], [92, 140, 196], v * 1.8);
  const hill = 0.5 + 0.1 * Math.cos(u * 6.5) - 0.06 * Math.sin(u * 13);
  if (v > 0.66) return mix([70, 118, 160], [26, 52, 82], (v - 0.66) * 3);
  return v > hill ? mix([58, 92, 96], [34, 60, 66], (v - hill) * 3) : sky;
}));
fs.writeFileSync(path.join(filesDir, 'Launch notes.txt'), 'Launch notes\n\n- Ship the build Friday\n- Record the video\n- Post the release notes\n');
fs.writeFileSync(path.join(data, 'fluxisland.conf'), `# Demo profile for the README media: nothing from the real PC shows up.
general {
    name = Sam
    auto_check_updates = false
}
island {
    visibility = always
    open_on_hover = false
}
events {
    brightness = false
    low_battery = false
    network = false
    bluetooth = false
    display = false
    mic = false
    privacy = false
    privacy_dots = false
    clipboard = false
}
notifications:enabled = false
launcher:files = false
weather:city =
calendar:reminders = false
media {
    lyrics = true
    lyrics_on_pill = true
}
`);

function startDemo(scale) {
  const env = { ...process.env, APPDATA: appdata, FLUX_DEBUG: '1', FLUX_DEMO_MEDIA: '1', FLUX_DEMO_MEDIA_PAUSE: pauseFlag, QT_SCALE_FACTOR: String(scale) };
  spawn(EXE, ['--silent'], { cwd: path.dirname(EXE), env, detached: true, stdio: 'ignore' }).unref();
}

const take = path.join(work, 'take');
const snaps = path.join(work, 'snaps');
fs.rmSync(take, { recursive: true, force: true });
fs.rmSync(snaps, { recursive: true, force: true });

// 1. the take, at 2x (the song starts paused, so the island opens on its idle clock)
fs.writeFileSync(pauseFlag, '');
startDemo(2);
await sleep(8); // past the start-up greeting
console.log(`recording ${TAKE_SECONDS} s into ${take}`);
const t0 = Date.now();
spawn(EXE, ['--ipc', 'record', take, String(TAKE_SECONDS)], { stdio: 'ignore' });
const cues = [];
for (const [at, what] of STORYBOARD) {
  const wait = at - (Date.now() - t0) / 1000;
  if (wait > 0) await sleep(wait);
  if (what === 'play') fs.rmSync(pauseFlag, { force: true });
  else spawn(EXE, ['--ipc', ...what], { stdio: 'ignore' });
  const actual = (Date.now() - t0) / 1000;
  cues.push({ at, what, actual });
  console.log(`  ${actual.toFixed(2)} s  ${what === 'play' ? 'the song plays' : what.join(' ')}`);
}
while (!fs.existsSync(path.join(take, 'frames.txt'))) await sleep(0.5);
fs.writeFileSync(path.join(take, 'cues.json'), JSON.stringify(cues, null, 1));
const frames = fs.readFileSync(path.join(take, 'frames.txt'), 'utf8').trim().split('\n').length;
console.log(`  ${frames} frames (${(frames / TAKE_SECONDS).toFixed(0)} fps)`);

// 2. pages and states the take passes too quickly (or not at all), each snapped on its own
const snap = async (name, settle = 2.2) => { await sleep(settle); ipc('snap', snaps, name); await sleep(1.2); };
ipc('expand', 'ai'); await snap('ai');
ipc('expand', 'media'); await snap('media-lyrics', 3.5);     // lyrics on (the demo profile's), mid-song
ipc('set', 'media:lyrics', 'false'); await snap('media', 1.6);
ipc('set', 'calendar:view', 'month'); ipc('expand', 'calendar'); await snap('calendar-month');
ipc('set', 'calendar:view', 'week');
ipc('timer', 'focus'); ipc('expand', 'timer'); await snap('focus');
ipc('timer', 'cancel');
spawnSync(EXE, ['--ipc', 'shelf', ...fs.readdirSync(filesDir).map(f => path.join(filesDir, f))], { stdio: 'ignore' });
ipc('expand', 'shelf'); await snap('shelf', 3);
ipc('launcher', '12*7'); await snap('launcher');
ipc('collapse'); await sleep(0.6);
// what extensions add: a page, and games beside the island's own
ipc('expand', 'habits'); await snap('habits');
ipc('game', 'menu'); await snap('games');
// the same Home in other palettes (then back to the demo's own)
for (const p of ['catppuccin', 'nord', 'gruvbox', 'rosepine']) {
  ipc('theme', p); ipc('expand', 'home'); await snap(`theme-${p}`, 1.8);
}
ipc('theme', 'oled');
ipc('collapse'); await sleep(1);
ipc('quit'); await sleep(1.5);

// 3. Settings → Appearance, at 1.5x (at 2x the screen is too short for the window)
startDemo(1.5);
await sleep(7);
ipc('settings', 'appearance'); await sleep(2.5);
ipc('snap', snaps, 'settings'); await sleep(1.5);
// Extensions: the list, then one extension's own settings page
ipc('settings', 'extensions'); await sleep(2.2);
ipc('snap', snaps, 'settings-extensions'); await sleep(1.5);
ipc('ext', 'settings', 'habits'); await sleep(2.2);
ipc('snap', snaps, 'settings-habits'); await sleep(1.5);
ipc('quit'); await sleep(1);
console.log(`snaps: ${fs.readdirSync(snaps).join(', ')}`);
console.log('done. Start your own island again, then: node tools/media/render.mjs ' + process.argv[2]);
