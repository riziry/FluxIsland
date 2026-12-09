// Repo watch's helper program: runs `git status` in the repository from its settings and tells the
// page what it found. It talks to the island in JSON lines over stdin / stdout (see
// docs/extensions/helpers.md): it hears `hello`, `settings`, `visible` and `message`, and
// answers with `state`. It looks only while the page is on screen (`visible`).
const { execFile } = require('node:child_process');
const readline = require('node:readline');

let folder = '';
let every = 5;
let visible = false;
let timer = null;

function send(msg) {
  process.stdout.write(JSON.stringify(msg) + '\n');
}

function look() {
  if (!folder) {
    send({ type: 'state', data: { ok: false, error: 'Pick a repository in Settings → Extensions' } });
    return;
  }
  execFile('git', ['-C', folder, 'status', '--porcelain=v1', '--branch'], { timeout: 8000, windowsHide: true },
    (err, stdout, stderr) => {
      if (err) {
        send({ type: 'state', data: { ok: false, error: (stderr || err.message).trim().split('\n')[0] } });
        return;
      }
      const lines = stdout.split('\n').filter(Boolean);
      // "## main...origin/main [ahead 1, behind 2]"
      const head = lines.length && lines[0].startsWith('## ') ? lines.shift().slice(3) : '';
      const branch = head.split('...')[0].replace('No commits yet on ', '');
      const ahead = Number((head.match(/ahead (\d+)/) || [])[1] || 0);
      const behind = Number((head.match(/behind (\d+)/) || [])[1] || 0);
      let staged = 0, changed = 0, untracked = 0;
      for (const l of lines) {
        if (l.startsWith('??')) untracked++;
        else {
          if (l[0] !== ' ') staged++;
          if (l[1] !== ' ') changed++;
        }
      }
      const name = folder.replace(/[\\/]+$/, '').split(/[\\/]/).pop();
      send({ type: 'state', data: { ok: true, name, branch, ahead, behind, staged, changed, untracked, at: Date.now() } });
    });
}

function schedule() {
  clearInterval(timer);
  timer = null;
  // only while the page is looked at: a helper that keeps working in the background costs power
  if (visible) {
    look();
    timer = setInterval(look, Math.max(2, every) * 1000);
  }
}

function settings(s) {
  folder = (s && s.folder) || '';
  every = (s && s.every) || 5;
  schedule();
}

readline.createInterface({ input: process.stdin }).on('line', (line) => {
  let msg;
  try { msg = JSON.parse(line); } catch { return; }
  if (msg.type === 'hello' || msg.type === 'settings') settings(msg.settings);
  else if (msg.type === 'visible') { visible = msg.value === true; schedule(); }
  else if (msg.type === 'message' && msg.name === 'refresh') look();
});
// stdin closes when the island stops it: go
process.stdin.on('end', () => process.exit(0));
