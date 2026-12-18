# Make it yours

Flux Island is meant to be changed. There are three ways, from no effort to a little code, and they
all work together:

1. **[In Settings](#1-in-settings)**: click through it. Every option has a live preview, and the
   search box finds any of them.
2. **[In one text file](#2-in-the-config-file)**: `fluxisland.conf`, in the spirit of Hyprland's
   config. Everything Settings sets, plus a little more: your own commands, every animation on its
   own. Keep it with your dotfiles.
3. **[With extensions](#3-with-extensions)**: new pages, floating windows, games and Home tiles,
   each with its own settings page. Get them from GitHub, or write your own in QML.

And [from scripts](#4-from-scripts): a running island takes commands from the command line.

---

## At a glance

| I want to… | In Settings | In the config file |
|---|---|---|
| Change the colors | Appearance → Theme | `appearance:palette = nord` |
| Use my own accent color | Appearance → Theme → Custom | `theme { accent = #e0af68 }` |
| Take the colors from my wallpaper | Appearance → Theme → Wallpaper | `appearance:palette = wallpaper` |
| Hang it from the screen edge (notch) | Appearance → Style | `appearance:style = notch` |
| Change its corners, background, border, font | Appearance | `appearance:corners = rounded` · `appearance:font = inter` |
| Make it bigger or smaller, or move it | Size & position | `island:size = large` · `island:offset_y = 6` |
| Put it on another screen, or let it follow me | Size & position → Screen | `island:monitor = 2` · `mouse` · `active` · `DELL` |
| Pick which pages show, and their order | Pages & Home | `pages:order = home, media, calendar` · `pages:hidden = shelf` |
| Pick Home's shortcut tiles | Pages & Home | `pages:home_tiles = search, timer, ai, settings` |
| Open it with a click instead of a hover | Mouse & touchpad | `island:open_on_hover = false` |
| Calm the animations down (or turn them off) | Animation | `animation:speed = slow` (or `off`) |
| Turn off one animation only | Animation → What moves | `animations { bump = off }` |
| No bouncing, flashing or sliding | Animation → Comfort | `animation:calm = true` |
| Save battery | Advanced → Saving power | `power:saver = battery` |
| Hide it completely over fullscreen apps | Visibility & clock | `island:fullscreen_tab = false` |
| Change a keyboard shortcut | Shortcuts | `hotkeys { launcher = Alt+Space }` |
| Keep Do not disturb apart from Windows' | Notifications | `notifications:follow_windows = false` |
| Keep copied pictures out of the clipboard history | Timer, To-do, Calendar & Shelf | `shelf:clip_images = false` |
| Add my own command to the launcher | (config file only) | `commands { github = https://github.com }` |
| Add a page, a window or a game | Extensions | `extensions { load = habits, comet }` |

Every key, with its values and default, is in the [config reference](config.md#every-key).

---

## 1. In Settings

Open it from the island's right-click menu, the tray icon, or `Ctrl+Alt+S`. `Ctrl+F` searches
every option by what it says; Esc closes it.

<p align="center"><img src="screenshots/settings.png" width="675" alt="Settings, Appearance section: a preview of the island closed and open, and the theme palettes"></p>

### Themes and colors

Settings → Appearance. Pick one of a dozen palettes (OLED, Graphite, Tokyo Night, Catppuccin,
Nord, Gruvbox, Rosé Pine, Aurora, Sunset, Forest), let your **wallpaper** choose the colors, or make
a **custom** one from an accent (two accents make a gradient) and a background tint. The preview
above the palettes shows the island closed and open as you go.

<table>
  <tr>
    <td align="center"><img src="screenshots/theme-catppuccin.png" width="400" alt="Home in the Catppuccin palette"><br><sub>Catppuccin</sub></td>
    <td align="center"><img src="screenshots/theme-nord.png" width="400" alt="Home in the Nord palette"><br><sub>Nord</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/theme-gruvbox.png" width="400" alt="Home in the Gruvbox palette"><br><sub>Gruvbox</sub></td>
    <td align="center"><img src="screenshots/theme-rosepine.png" width="400" alt="Home in the Rosé Pine palette"><br><sub>Rosé Pine</sub></td>
  </tr>
</table>

The same section sets the **style** (pill or notch), **corners** (capsule, rounded, square), the
**background** (dark, card, accent, gradient), the **border**, **shadows** and the **font** (Inter,
JetBrains Mono, Segoe UI, or any font you have).

In the config file, a palette's single colors can be replaced on top of it:

```ini
appearance:palette = tokyonight
theme {
    accent = #e0af68      # everything else (text, cards…) is worked out from it
}
```

### The island

- **Size & position**: a size preset and a finer scale, how wide it opens, and where it sits.
- **Visibility & clock**: always shown, smart (steps aside when a window sits under it), or
  hidden until you need it; what it does over fullscreen games and video; the idle clock.
- **Mouse & touchpad**: hover or click to open, how long to rest the pointer, the wheel for volume,
  which way a swipe turns the pages.
- **Notifications**: which events show, for how long, which apps are muted, Do not disturb.

### Pages and Home

Settings → Pages & Home: which pages show and in what order (drag them), the page the island
opens on, Home's shortcut tiles (including your own commands and extensions' tiles), and the
weather's city. Each page's own options are in its section (Media, Timer & To-do, AI chat…).

Settings → Advanced → *Page loading* sets, per page, when it's built and whether it lets its
memory go after a while: handy on a PC with little memory. The defaults are fine for most.

### Motion

Settings → Animation: the overall speed (or off), springiness, how pages change (slide, fade,
stack, zoom), and **each animation on its own** (the island's shape, pages, the bump when a note
arrives, the shine, rolling digits, confetti…): on or off, faster or slower, with a live preview.

---

## 2. In the config file

```
%APPDATA%\FluxIsland\fluxisland.conf
```

Open it from Settings → Advanced → Config file → **Edit**, or `FluxIsland.exe --ipc config open`.

- It's written on the first start with every key, its value and a comment saying what it does.
- **Save it and the island changes right away** (only the renderer waits for a restart).
- **It goes both ways**: Settings writes its changes into the same lines, so use whichever you
  like. Delete a line to let Settings decide that value again.
- **Mistakes don't break it**: a line it can't read is skipped, and a note on the island names
  the line and what's wrong.
- API keys stay out of it (they're kept encrypted in `settings.json`).

```ini
# a comment: a # at the start of a line, or " # " after a value
$accent = #7aa2f7                 # a variable, used below as $accent

island {
    size = large                  # compact | default | large
    visibility = smart            # always | smart | auto_hide
}

appearance {
    palette = catppuccin
    style = notch
}

theme {
    accent = $accent
}

clock:seconds = true              # one key on its own line

animations {
    bump = off                    # no nudge when a notification arrives
    pages = on, 0.8, , fade       # on, a little faster, its own curve (none), fading
}

source = ~/island-themes/night.conf   # read another file here
```

The full guide (values, quotes, colors, variables, several files, Bézier curves, every key) is
[the config reference](config.md).

### Your own commands and shortcuts

Give a name to a link, a folder, a program or a terminal command. It then works in the launcher
(type its name), as a Home tile, with a shortcut of its own, and from scripts (`--ipc run <name>`):

```ini
commands {
    github     = https://github.com
    notes      = notepad.exe
    update-all = >winget upgrade --all     # > runs it in a terminal
}

hotkeys {
    github = Ctrl+Alt+G                    # one of your commands
    ai =                                   # empty: no shortcut
}
```

### Sharing your setup

`source = <file>` reads another file at that spot, and files you source are watched too. Keep
themes in their own files and swap one line (or copy a file over `current.conf`) to switch:

```ini
source = themes/current.conf
```

To move your whole setup to another PC, copy `fluxisland.conf` (and the files it sources).

---

## 3. With extensions

An extension adds something new to the island: a **page** in the open island, a **floating
window** on the desktop, **games** on the Games page, **Home tiles**, and its own **settings**.
They're folders with an `extension.json` and a few QML files, so anyone can write one, keep it in
a GitHub repository, and share it.

<table>
  <tr>
    <td align="center" width="50%"><img src="screenshots/settings-extensions.png" width="420" alt="Settings → Extensions: one switch for all of them, tabs for Installed, Get more and Develop, and a row for each extension with its picture, what it adds, a gear for its settings and its switch"><br><sub>Settings → Extensions</sub></td>
    <td align="center" width="50%"><img src="screenshots/settings-extension-page.png" width="420" alt="An extension's own page in Settings: who made it, its switch and buttons, and its settings in groups: a list of habits as chips, a weekly goal slider, a color"><br><sub>An extension's settings page</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/habits.png" width="400" alt="The Habits extension's page in the open island: three habits ticked off this week, weekly goals and streaks"><br><sub>Habits, an example extension's page</sub></td>
    <td align="center"><img src="screenshots/games.png" width="400" alt="The Games page with extensions' games after the island's own four"><br><sub>Extensions' games join the island's own</sub></td>
  </tr>
</table>

### Turning them on, and their settings

Settings → Extensions lists every extension you have, each with a switch (an extension runs only
while it's on) and a gear. A click opens its page: its **Settings** (switches, sliders, choices,
colors, folders, lists, in groups, or a settings page the extension made itself), its **Details**,
and its **Log**. Its settings are in the config file too:

```ini
extensions {
    load = habits, comet
}
plugin {
    comet {
        difficulty = hard
        ship = #e0af68
    }
}
```

### Getting more

Settings → Extensions → **Get more**: type the GitHub repository (`owner/repo`) and press Install.
It's downloaded (a release is checked by its size and checksum) and read, but not installed yet:
Settings shows what it can do, from what it adds to the island to whether it uses the internet,
reads or changes your files, starts programs or changes Windows' settings, each with where in its
files it was seen. *Open its files* to read them yourself. Then **Trust and install** (and turn it
on, if you like) or **Don't install**. Updates show on its row; an update that can do more than
the copy you have shows what's new and asks again. Removing one keeps what it saved, for if it
comes back. From a terminal: `FluxIsland.exe --ext install owner/repo` prints the same read, and
installs it only with `--trust`.

Got one as a folder (from a friend, a zip you unpacked, one you wrote)? **Import…** under *From a
folder* opens Windows' folder picker: pick its folder, or a folder holding it. It's copied and
read the same way, and goes in only once you trust it; importing the same folder again updates it.
From a terminal: `FluxIsland.exe --ext import <folder>` (with `--trust` to install).

Extensions run as part of the island, like Neovim or zsh plugins: they can do what the island can.
The read is a quick look at their files, not a sandbox (code can hide what it does), so install
only the ones you trust. An installed one's **Details** keep what its read found.

### Making your own

Settings → Extensions → **Develop** → *New extension*: pick a page, a window, a game, a helper
program, or all of them (the template), name it, and click *Make it*. Its folder opens, already
running; every time you save a file in it, the island reloads it.

- **The guide**: [docs/extensions](extensions/README.md), starting with a
  [tutorial](extensions/tutorial.md) from an empty folder to a published release.
- **Examples** to copy from: [extensions/examples](../extensions/examples) (a page, a sticky note,
  Snake, Repo watch, Habits, Comet) and [the template](../extensions/template).
- **Its settings page**: declare settings in `extension.json` and Settings builds the page for
  you, or make your own: [Settings](extensions/settings.md).
- **Any language** for what QML can't do: a helper program (Node, Python, an .exe) that talks to
  your page in JSON lines: [Helper programs](extensions/helpers.md).

---

## 4. From scripts

A running island takes commands from a second `FluxIsland.exe`:

```bat
FluxIsland.exe --ipc expand media          :: open it on a page
FluxIsland.exe --ipc timer 300             :: a 5-minute timer
FluxIsland.exe --ipc set island:scale 1.2  :: change any setting by its config name
FluxIsland.exe --ipc run update-all        :: run one of your commands
```

Handy for AutoHotkey, Stream Deck buttons and scheduled tasks. Every command:
[the command line reference](ipc.md).
