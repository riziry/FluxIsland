# Helper programs

QML draws and reacts; it can't run `git`, read a folder, call a web API with a secret, or talk to a
device. For that an extension brings a **helper**: a program in whatever language you like,
started by the island in the extension's folder, without a console window. The QML and the helper
talk through the island.

```json
"helper": { "run": "node helper.js", "start": "open" }
```

The [repo-watch example](../../extensions/examples/repo-watch) is a page whose Node helper runs
`git` and reports a repository's branch and changes. `FluxIsland.exe --ext new <id> helper` copies
it.

## What it runs

`run` is a program and its arguments, as in the Run dialog:

- a program in the extension's folder (`helper.exe`, `bin\tool.exe`): that file;
- otherwise one on PATH (`node`, `python`, `deno`, `pwsh`): whoever uses the extension needs it
  installed. Say so in your README.

It starts in the extension's folder, with `FLUX_EXTENSION=<id>` in its environment.

## When it runs

| `start` | |
|---|---|
| `open` (default) | From the moment its page, window or game is on screen until `stop_after` seconds (default 60) after it last was |
| `always` | As long as the extension is on (for one that watches something and notifies you) |

It's stopped when the extension is turned off, when the island quits (with anything it started),
and started over when its files change in a development folder. One that stops by itself
`restarts` times (default 3) within a minute isn't started again until its files change or it's
turned on again; its log says so. The user can turn all helper programs off (Settings →
Extensions → Switches, `extensions:helpers`); your extension should still show something
sensible without its helper.

```json
"helper": { "run": "node helper.js", "start": "open", "stop_after": 300, "restarts": 5 }
```

## How it talks

JSON lines over stdin and stdout: one JSON object per line, UTF-8. **stdout is only for these
lines**; print anything else to stderr.

| The island sends | When |
|---|---|
| `{"type":"hello","api":1,"id":"…","settings":{…},"data":{…}}` | First, as it starts. `data`: what the extension keeps (`ext.store`) |
| `{"type":"settings","settings":{…}}` | Its [settings](settings.md) changed |
| `{"type":"visible","value":true}` | Its page, window or game came on screen (`false`: went off). Stop working while it's off |
| `{"type":"message","name":"…","data":…}` | The QML called `ext.send(name, data)` |

| The helper sends | Does |
|---|---|
| `{"type":"state","data":{…}}` | `ext.state` in its QML becomes this |
| `{"type":"patch","data":{…}}` | These keys of `ext.state` change (`null` removes one) |
| `{"type":"message","name":"…","data":…}` | `ext.message(name, data)` fires in its QML |
| `{"type":"toast","title":"…","subtitle":"…","glyph":"…"}` | A note on the island |
| `{"type":"notify","title":"…","body":"…"}` | A notification (kept on the Notifications page) |
| `{"type":"store","key":"…","value":…}` | Kept between runs, as `ext.store.set` |
| `{"type":"log","text":"…"}` | A line in its log ([Debugging](debugging.md)) |

When stdin closes, quit: the island is done with it.

## In QML

```qml
ExtPage {
    id: page
    // what the helper publishes
    readonly property string branch: page.ext ? (page.ext.state.branch || "") : ""

    Button {
        text: "Refresh"
        onClicked: page.ext.send("refresh", {})
    }
    Connections {
        target: page.ext
        function onMessage(name, data) {
            if (name === "error") page.ext.toast({ title: "git", subtitle: data })
        }
    }
}
```

`ext.state` is `{}` until the helper says something, and again after it stops.

## Small helpers

Node:

```js
const readline = require("readline");
const send = (msg) => process.stdout.write(JSON.stringify(msg) + "\n");

readline.createInterface({ input: process.stdin }).on("line", (line) => {
  const msg = JSON.parse(line);
  if (msg.type === "hello") send({ type: "state", data: { ready: true } });
  if (msg.type === "message" && msg.name === "ping") send({ type: "message", name: "pong", data: msg.data });
}).on("close", () => process.exit(0));
```

Python (run it with `python -u helper.py`, or flush each line, or the island hears nothing until
Python's buffer fills):

```python
import json, sys

def send(msg):
    print(json.dumps(msg), flush=True)

for line in sys.stdin:
    msg = json.loads(line)
    if msg["type"] == "hello":
        send({"type": "state", "data": {"ready": True}})
    elif msg["type"] == "message" and msg["name"] == "ping":
        send({"type": "message", "name": "pong", "data": msg["data"]})
```

## Being a good helper

- **Publish when something changed**, not on a timer: each state reaches the extension's QML.
  State and messages go only to that extension's QML, so a chatty helper wakes nothing else, but
  it still costs.
- **Do nothing while it isn't `visible`** (with `start: open` the island stops it a minute later
  anyway).
- **Use `start: open`** unless it truly has to run in the background.
- **Quit when stdin closes.** The island stops it (and what it started) on quit either way.

## Debugging it

Its log in Settings → Extensions (the arrow on its row) has its starts and stops, what it wrote on
stderr, its `log` lines, and any stdout line that wasn't JSON. With debug mode on, every line to
and from it is there too. `error.log` (`%APPDATA%\FluxIsland\error.log`) gets its stderr as well.
See [Debugging](debugging.md#its-helper).
