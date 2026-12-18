# Troubleshooting

| Problem | Try |
|---|---|
| The island shows as a black box | Settings → Advanced → Renderer → **Compatible**, then restart it. |
| Starting it does nothing, or opens an old island | Only one island runs at a time. An older one (v1, or *Dynamic Island* from before 2.7) is probably still running: quit it from its tray icon and start Flux Island again. |
| App notifications don't appear | Allow notification access once: **Windows Settings → Privacy & security → Notifications → Let apps access your notifications**. Check that the app's own Windows notifications are on, that it isn't muted in Settings → Notifications, and that Do not disturb is off, Windows' own too (the island follows it unless you turn that off in Settings → Notifications). |
| No song shows | The player has to show media controls in Windows (the box by the volume flyout). Most do: Spotify, browsers, YouTube Music, the Media Player app. |
| Lyrics or weather don't show | They're off until you turn them on: the Lyrics button on the Media page, a city in Settings → Pages & Home. Some songs have no lyrics on LRCLIB. |
| A hotkey doesn't work | Another app owns it. Settings → Shortcuts shows it in red; pick another combination. |
| The island is on the wrong screen | Settings → Size & position → *Screen*. A screen picked by name that isn't connected leaves the island on the main screen until it's back. *Where the pointer is* and *Where you're working* wait until the island is closed to move. |
| The sound bars or the album glow are gone | Power saving is on: Settings → Advanced → *Saving power* says why (energy saver, on battery), and has a switch for each thing it turns down. |
| Everything fades instead of sliding or bouncing | Calm motion is on, yours or because Windows' *Animation effects* are off: Settings → Animation → *Comfort*. |
| A line in the config file doesn't apply | The note on the island (and Settings → Advanced → Config file) names the line and what's wrong with it; `error.log` lists every one. |
| An extension's page is blank or says it didn't load | Its card says why, with the file and line. Settings → Extensions → the extension → **Log** has its errors. Turn on *Debug mode* (Develop tab) while you work on one. |
| An extension's setting doesn't take | Its page in Settings → Extensions says when the config file's value isn't one it accepts. |
| AI says "not signed in" | Settings → AI chat → Sign in, or *Check now* after signing in. |
| Wallhaven NSFW shows nothing | Add the API key and allow NSFW in your Wallhaven account (see the [user guide](user-guide.md#wallhaven-nsfw)). |
| "Couldn't read todos.json" (or another data file) | The file was there but isn't valid JSON, often after a hand edit. The island renamed it to `todos.bad-<date-time>.json` beside the original and started without it, so nothing in it was overwritten. Click the note to see it in File Explorer. `error.log` names the line that's wrong. Fix the file, quit the island, give the file its old name back and start the island again. |
| "Flux Island closed unexpectedly" | It crashed. Windows starts it again by itself (if it had run a minute). See [Reporting a problem](#reporting-a-problem). |
| "The update to v… didn't start" | The new version couldn't start on this PC, so the island put the previous one back. `error.log` says why; About still offers the update, so you can try again. |
| SmartScreen says it "protected your PC" | The app isn't code-signed yet. **More info → Run anyway**. |

## Getting a log

Everything that goes wrong is written to `%APPDATA%\FluxIsland\error.log`. For more detail:

1. Quit the island (tray icon → Quit).
2. Start it with the debug switches, from a terminal:

   ```powershell
   $env:FLUX_DEBUG = "1"                          # a trace of what it does, in error.log
   $env:FLUX_QML_LOG = "$env:TEMP\flux-qml.log"   # every message from the interface
   & "$env:LOCALAPPDATA\Programs\FluxIsland\FluxIsland.exe"
   ```

3. Do what goes wrong, then look at both files.

## Reporting a problem

Open an [issue](https://github.com/riziry/FluxIsland/issues) with:

- what you did, what you expected, and what happened;
- your Windows version and the island's (Settings → About);
- the end of `error.log` (after a crash, the `CRASH` or `PANIC` line is the one that matters).

A crash also leaves a small dump in `%APPDATA%\FluxIsland\crashes`. It can hold bits of what was
on screen (a notification, a song title), so share it only privately, if asked.
