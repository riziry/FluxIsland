// What the README media show, in one place: the storyboard record.mjs plays while the island
// records itself, and the jobs render.mjs runs on that take. Times are seconds into the take.

/** The storyboard: [seconds into the take, what, the --ipc command (or "play": the demo song starts)] */
export const TAKE_SECONDS = 60;
export const STORYBOARD = [
  [2.6, 'play'],
  [6.6, ['timer', '600']],
  [10.2, ['simulate', 'notify']],
  [15.6, ['simulate', 'volume']],
  [18.2, ['expand', 'home']],
  [21.2, ['page', 'media']],
  [23.6, ['media', 'next']],
  [26.4, ['page', 'calendar']],
  [28.8, ['page', 'notifications']],
  [31.0, ['page', 'timer']],
  [33.0, ['page', 'todo']],
  [35.0, ['page', 'system']],
  [36.8, ['game', 'sudoku']],
  [38.8, ['page', 'habits']],
  [41.4, ['collapse']],
  [42.8, ['launcher', 'schedule dentist tomorrow 3pm']],
  [46.4, ['collapse']],
  [47.4, ['set', 'appearance:style', 'notch']],
  [50.8, ['simulate', 'charging']],
  [54.0, ['set', 'appearance:style', 'pill']],
];

const ZOOM = [[0, 1.3], [17.7, 1.06], [41.35, 1.3], [42.5, 1.06], [46.45, 1.3]];
const CAPTIONS = [
  { from: 3.0, to: 6.45, title: 'Live activities', sub: "The song that's playing, its lyrics line by line, and bars that move to the beat" },
  { from: 6.95, to: 10.05, title: 'Liquid bubbles', sub: 'A running timer splits off into a bubble of its own' },
  { from: 10.5, to: 15.3, title: 'Notifications', sub: 'Messages from any app, grouped and one click away' },
  { from: 15.85, to: 18.05, title: 'Volume & brightness', sub: 'Drag the bar right on the island' },
  { from: 18.5, to: 21.05, title: 'Home', sub: 'Your day at a glance, with the shortcuts you choose' },
  { from: 21.45, to: 23.5, title: 'Media', sub: 'Artwork, controls, a live visualizer and synced lyrics' },
  { from: 23.8, to: 26.2, title: 'The next song', sub: 'Its artwork and title slide in the way you skipped' },
  { from: 26.65, to: 28.6, title: 'Calendar', sub: 'Your week at a glance, added in plain words' },
  { from: 29.05, to: 30.8, title: 'Notification center', sub: 'Everything you missed, in one list' },
  { from: 31.25, to: 32.8, title: 'Timer & Focus', sub: 'Countdowns and focus sessions with a ring' },
  { from: 33.25, to: 34.8, title: 'To-do', sub: 'Quick tasks with due dates, or the list in its own window' },
  { from: 35.25, to: 36.6, title: 'System', sub: 'CPU, memory and disk at a glance' },
  { from: 37.05, to: 38.6, title: 'Games', sub: 'Sudoku, Blocks, Mines and Merge for a quick break' },
  { from: 39.05, to: 41.2, title: 'Extensions', sub: 'Pages, games and windows anyone can make, like this habit tracker' },
  { from: 43.0, to: 46.2, title: 'Launcher', sub: 'Alt+Space for apps, files, math, timers and your schedule' },
  { from: 47.6, to: 50.6, title: 'Pill or notch', sub: 'Switch styles and watch it morph to the screen edge' },
  { from: 51.0, to: 54.0, title: 'Reacts to your PC', sub: 'Charging, battery, Wi-Fi, Bluetooth, displays and more' },
];
const TAGLINE = 'A living island for the top of your Windows screen';

export const JOBS = {
  // the promo: 1080p60 MP4, the whole tour
  promo: {
    take: 'take', width: 1920, fps: 60, mockup: true, islandScale: 1, captionY: 905,
    segments: [[0, 59.6]], xfade: 0.35, zoom: ZOOM, zoomDur: 0.9, captions: CAPTIONS,
    cards: [
      { from: 0.15, to: 2.75, y: 600, lines: [TAGLINE] },
      { from: 52.4, to: 99, y: 560, lines: [TAGLINE, 'Free and open source  ·  Windows 10 & 11', 'mono:github.com/riziry/FluxIsland'] },
    ],
    format: 'mp4', out: 'out/flux-island-promo', bitrate: 6e6,
  },
  // the README loop: animated WebP, the highlights, cropped close so the text reads at README width
  readme: {
    take: 'take', width: 840, fps: 30, mockup: true, islandScale: 1, captionY: 905, crop: { x: 360, y: 24, w: 1200, h: 980 },
    segments: [[2.4, 15.4], [18.0, 30.9], [38.7, 41.3], [47.2, 50.9]], xfade: 0.3, zoom: ZOOM, zoomDur: 0.9,
    captions: CAPTIONS.filter(c => !['Volume & brightness', 'Timer & Focus', 'To-do', 'System', 'Games', 'Launcher', 'Reacts to your PC'].includes(c.title)),
    cards: [], fadeIn: 0.3, fadeOut: 0.3, format: 'webp', out: 'out/demo', quality: 0.85,
  },
  // the banner, the GitHub social card, and the screenshots (2x crops of steady moments in the take,
  // and the snaps record.mjs takes after it)
  stills: {
    take: 'take',
    banners: [
      { out: 'out/banner.webp', width: 1760, height: 700, radius: 28, k: 1, t: 10.0, islandScale: 1.25, islandTop: 0, quality: 0.9,
        titleY: 410, titleSize: 124, tagline: TAGLINE, taglineGap: 76, taglineSize: 40, chipsY: 548, chipSize: 23,
        chips: ['Live activities', 'Notifications', 'Music & lyrics', 'Calendar', 'AI chat', 'Themes', 'One config file', 'Extensions'] },
      { out: 'out/social-preview.jpg', width: 1280, height: 640, radius: 0, k: 0.8, t: 10.0, islandScale: 0.95, islandTop: 6, quality: 0.9,
        titleY: 352, titleSize: 100, tagline: TAGLINE, taglineGap: 64, taglineSize: 32, chipsY: 466, chipSize: 19,
        chips: ['Live activities', 'Notifications', 'Music & lyrics', 'AI chat', 'Themes', 'Extensions'] },
    ],
    crops: [
      [2.0, 'pill-idle'], [6.4, 'pill-music'], [10.0, 'pill-music-timer'], [13.5, 'event-notify'], [17.0, 'event-volume'],
      [21.0, 'home'], [28.6, 'calendar'], [30.8, 'notifications'], [32.8, 'timer'], [34.8, 'todo'], [36.6, 'system'],
      [38.6, 'sudoku'], [46.0, 'launcher-schedule'], [50.5, 'pill-notch'], [52.6, 'event-charging'],
    ].map(([t, name]) => ({ t, out: `out/screenshots/${name}.png` })).concat([
      ['ai', 'ai'], ['media', 'media'], ['media-lyrics', 'media-lyrics'], ['calendar-month', 'calendar-month'],
      ['focus', 'focus'], ['shelf', 'shelf'], ['launcher', 'launcher'],
      ['habits', 'habits'], ['games', 'games'],
      ['theme-catppuccin', 'theme-catppuccin'], ['theme-nord', 'theme-nord'], ['theme-gruvbox', 'theme-gruvbox'], ['theme-rosepine', 'theme-rosepine'],
    ].map(([snap, name]) => ({ file: `snaps/${snap}-island.png`, out: `out/screenshots/${name}.png` }))).concat([
      { file: 'snaps/settings-settings.png', out: 'out/screenshots/settings.png', pad: 18 },
      { file: 'snaps/settings-extensions-settings.png', out: 'out/screenshots/settings-extensions.png', pad: 18 },
      { file: 'snaps/settings-habits-settings.png', out: 'out/screenshots/settings-extension-page.png', pad: 18 },
    ]),
  },
};
