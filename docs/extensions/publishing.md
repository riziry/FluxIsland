# Publishing

An extension is shared through GitHub: people install it by naming its repository, and get your
new releases as updates.

## The repository

Put the extension's files at the top of a repository: `extension.json` next to your README.

```text
flux-cups/
  extension.json
  Page.qml
  Window.qml
  README.md
  .github/workflows/release.yml
```

A repository with several extensions works too: one folder each (`extensions/cups/extension.json`),
installed by naming the folder (below).

Write in the README what it does, a screenshot, and what it needs (a helper's program, like Node
or Python).

## Releases

A release with a `.zip` of the extension is what installs and updates use. The
[template's workflow](../../extensions/template/.github/workflows/release.yml) makes one each time
you push a version tag:

1. Set `version` in `extension.json` (`1.2.0`).
2. Commit, then tag and push:

   ```powershell
   git tag v1.2.0
   git push origin main v1.2.0
   ```

3. The workflow checks that the tag matches the manifest's version, zips the extension (leaving out
   `.git`, `.github`, `.gitignore`, `.qmlls.ini`) and makes the release with the zip.

Copy the workflow to `.github/workflows/release.yml` in your repository, or start from the
template (`FluxIsland.exe --ext new <id> template`), which has it.

Making the zip by hand works too: attach a `.zip` with `extension.json` at its top (or in one
folder) to a GitHub release. The island takes the latest release's first `.zip`.

## How people install it

Settings → Extensions → **Get more** → **Install one**, or a terminal:

| They type | They get |
|---|---|
| `you/flux-cups` | The latest release's zip. Without releases: the default branch as it is now |
| `you/flux-cups@dev` | The `dev` branch as it is now |
| `you/collection/extensions/cups` | That folder of the default branch |
| `you/collection@dev/extensions/cups` | That folder of a branch |
| `https://github.com/you/flux-cups/tree/dev/extensions/cups` | The same, as a link |

```powershell
FluxIsland.exe --ext install you/flux-cups
```

What arrives is checked (its size and, when GitHub gives one, its SHA-256), checked like any
extension, put in the extensions folder **turned off**, and remembered with where it came from.
The first time they turn it on, Settings asks: *it runs as part of the island; turn it on only if
you trust where it came from.*

## Updates

Settings → Extensions → Get more → **Check now** (or `FluxIsland.exe --ext update`) asks GitHub, for each
extension installed from it:

- installed from a release: is there a release whose version (its tag, `v` or not) is newer than
  the one installed?
- installed from a branch or a folder: has the branch a new commit?

**Update** gets it. The old copy is set aside until the new one is in place, so a failed update
leaves the old one working. What the extension keeps (`ext.store`) and its settings stay.

So: **raise `version` for every release**, and tag it. A release with the same or a lower version
isn't offered.

## Versions and the API

- `version` is yours: `1.0.0`, `1.1.0`, `2.0.0`.
- `api` is the extension API you wrote it for (`1`). An island that has a lower API doesn't load
  it and says it needs a newer Flux Island. A newer island keeps loading `api: 1` extensions.

## Before you publish

- Remove what you only needed while writing it (debug `console.log`s are fine: they only reach its
  log).
- Read [Rules](rules.md): the island runs all day, and yours runs with it.
- Give it a license, so people know what they may do with it.
