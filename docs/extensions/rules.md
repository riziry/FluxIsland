# Rules

## Keep the island light

The island runs all day, drawn over everything; an extension is part of it. What it costs is what
the user's PC pays all day.

- **No animation that runs forever.** Animate what changes, and stop. A game's loop runs only
  while it's played (`running: started && !paused`).
- **Stop when nobody's looking.** Timers, polling and animations only while `ext.onScreen` (a
  game: while `!paused`).
- **`ext.store` is for what must survive a restart**, not for every frame: each change reaches the
  island and, a moment later, the disk. 256 KB is the most it keeps.
- **A floating window costs a window**: about 15–25 MB and threads of its own. Open one when the
  user asks for it.
- **A helper is a process.** Use `start: open` unless it truly has to run in the background, and
  have it do nothing while it isn't `visible`.
- **Animate through `Motion`**, so the user's speed and "animations off" reach your extension too.
  No bare durations or easing curves.
- **No blur effects** (`MultiEffect` blur, `FastBlur`) on things that move: the island redraws its
  whole window every frame something moves.
- **Heavy JavaScript goes to a `Worker`**, so the island never stutters while yours thinks.
- **A heavy page you open now and then:** `"build": "visit"` and a `release` time, so it costs
  nothing until it's opened and gives its memory back after.

Every knob and its default: [Loading and performance](performance.md).

## Trust

An extension runs as part of the island, like a plugin in Neovim or zsh: it can do whatever the
island can, and its helper program runs with the user's rights. There's no sandbox. So:

- **Nothing from GitHub goes in unread.** Before an install, the island reads the extension's
  manifest and code and shows the user what it can do, each with where it was seen
  (`helper.js:12`): a helper program, other programs it starts, Windows' settings, what you type or
  see, files it changes or reads, the internet (with the addresses in its code), the clipboard,
  links it opens, `Backend` used directly, code that's hard to read (eval, encoded text, minified
  lines), compiled programs and bundled packages it couldn't read, and what it adds to the island.
  The user installs it only by saying they trust it. An update that can do more than the copy
  they have shows what's new and asks again.
- That read is a quick look at the text, not a sandbox: code can hide what it does. Install only
  extensions whose source you trust, the way you would a script.
- An installed extension is **off until the user turns it on** (or asks for it to be turned on
  when they install it).
- As an author: do what your README says and nothing else. Don't send data anywhere the user
  didn't ask for. Ask before deleting anything. Keep your code readable (no encoded or minified
  code), and say in your README why you need anything the read finds outside the island: users
  see it before they install.

## What's API, and what isn't

The API is what keeps working across versions:

- `extension.json` as [documented](manifest.md);
- the [`ext` object](api.md);
- the names `import Flux` gives ([the SDK](sdk.md)), and their documented properties;
- the [helper protocol](helpers.md).

Everything else is the island's insides: `Backend`, the island's components by their own names,
its pages, its slices. They change whenever the island needs them to, and an extension that uses
them may break with the next update. When the API itself has to change, `api` goes up, and the
island keeps loading extensions written for the older one.

If something you need is missing from the API, open an issue on the island's repository: that's
how it grows.
