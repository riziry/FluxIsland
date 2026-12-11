//! Extensions: pages, floating windows, games and Home tiles made by anyone (see
//! docs/extensions/README.md). Which were found and which run, what each keeps between runs, their
//! floating windows, and the Extensions slice.
//!
//! Owns what was found on disk (`extensions::registry`), the loaded extensions' data
//! (`ext.store`, written a moment after it changes), and a reload count per extension (its QML is
//! built again when that goes up: a file in its development folder changed). Which run, their
//! settings and their windows' places are settings (`ext_load`, `plugin_settings`, `ext_floats`).

use crate::extensions::install::Staged;
use crate::extensions::manifest::{GameDecl, SettingDecl};
use crate::extensions::registry::{self, file_url, Ext};
use crate::extensions::review::Access;
use crate::extensions::store;
use crate::features::pages::{PageInfo, HOME_SHORTCUT_CATALOG};
use crate::store::{AppSettings, ExtFloatState};
use serde_json::{json, Map, Value};
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};

/// The key an extension's game goes by (Games page, best scores): `ext:<extension>/<game>`.
pub fn game_key(ext: &str, game: &str) -> String {
    format!("ext:{}/{}", ext, game)
}

/// One of a loaded extension's Home tiles.
#[derive(Clone, Debug, PartialEq)]
pub struct ExtTile {
    /// what `pages:home_tiles` calls it
    pub key: String,
    pub label: String,
    pub icon: String,
    pub ext: String,
    /// "page" | "float"
    pub opens: String,
}

pub struct Extensions {
    found: Vec<Ext>,
    /// each loaded extension's data (`ext.store`)
    data: HashMap<String, Map<String, Value>>,
    /// data changed since it was last written
    dirty: HashSet<String>,
    /// how many times each one's files were reloaded
    revs: HashMap<String, u32>,
    installed_root: PathBuf,
    data_root: PathBuf,
    /// installed from GitHub with a newer version there: id → that version
    updates: HashMap<String, String>,
    /// an install / update / check on its way (Settings waits for it)
    busy: bool,
    /// what the last one said, and whether it went wrong
    note: (String, bool),
    /// what that work is about: "github" or "folder"
    origin: &'static str,
    /// debug mode: when each one's last error popped up (one error a frame mustn't flood the island)
    error_toasts: HashMap<String, std::time::Instant>,
    /// Settings is asked to open this one's page, on a tab ("settings", "details", "log"), and how
    /// many times (the same one again opens it again)
    show: (String, u32, String),
    /// downloaded and read, waiting for you to trust it or not (Settings shows what it can do)
    review: Option<Staged>,
    /// installing this one, trusted on its review: (its id, turn it on once it's in)
    after_review: Option<(String, bool)>,
}

/// Debug mode: one extension's errors pop up at most this often.
const ERROR_TOAST_GAP: std::time::Duration = std::time::Duration::from_secs(3);

impl Extensions {
    /// Settings → Extensions opens this one's page, on `tab` ("settings", "details", "log").
    pub fn show_page(&mut self, id: &str, tab: &str) {
        self.show = (id.to_string(), self.show.1 + 1, tab.to_string());
    }

    /// Settings closed: the ask is done (a Settings opened later doesn't open those details
    /// again). True when there was one.
    pub fn clear_show(&mut self) -> bool {
        !std::mem::take(&mut self.show.0).is_empty()
    }

    /// Debug mode: whether an error of `id` may pop up now (not within ERROR_TOAST_GAP of the
    /// last one; the rest are in its log).
    pub fn may_toast_error(&mut self, id: &str, now: std::time::Instant) -> bool {
        if id.is_empty() {
            return false;
        }
        match self.error_toasts.get(id) {
            Some(t) if now.duration_since(*t) < ERROR_TOAST_GAP => false,
            _ => {
                self.error_toasts.insert(id.to_string(), now);
                true
            }
        }
    }

    pub fn new(s: &AppSettings) -> Self {
        Self::with_roots(s, registry::installed_root(), store::data_root())
    }

    pub fn with_roots(s: &AppSettings, installed_root: PathBuf, data_root: PathBuf) -> Self {
        let mut e = Self {
            found: Vec::new(),
            data: HashMap::new(),
            dirty: HashSet::new(),
            revs: HashMap::new(),
            installed_root,
            data_root,
            updates: HashMap::new(),
            busy: false,
            note: (String::new(), false),
            origin: "github",
            error_toasts: HashMap::new(),
            show: (String::new(), 0, String::new()),
            review: None,
            after_review: None,
        };
        e.rescan(s);
        e
    }

    // ---- installs from GitHub or a folder (extensions::install; the work happens on a worker) ----

    pub fn busy(&self) -> bool {
        self.busy
    }

    pub fn set_busy(&mut self, busy: bool, note: &str) {
        self.busy = busy;
        self.note = (note.to_string(), false);
    }

    /// What the work under way (and its note) is about: "github" or "folder" (Settings says it
    /// on that one's row).
    pub fn set_origin(&mut self, origin: &'static str) {
        self.origin = origin;
    }

    /// An install, update or check finished: what to say (and whether it went wrong).
    pub fn done(&mut self, note: String, error: bool) {
        self.busy = false;
        self.note = (note, error);
    }

    /// The updates found (id → version); one that was just installed goes.
    pub fn set_updates(&mut self, updates: HashMap<String, String>) {
        self.updates = updates;
    }

    pub fn clear_update(&mut self, id: &str) {
        self.updates.remove(id);
    }

    /// What `install` takes to fetch it again: "owner/repo[@branch][/path]" (one from GitHub).
    pub fn source_target(&self, id: &str) -> Option<String> {
        let src = self.found.iter().find(|e| e.id() == id)?.source.as_ref().filter(|s| s.is_github())?;
        let mut t = src.repo.clone();
        if !src.branch.is_empty() {
            t = format!("{}@{}", t, src.branch);
        }
        if !src.path.is_empty() {
            t = format!("{}/{}", t, src.path);
        }
        Some(t)
    }

    /// The installed extensions from GitHub: (id, where they came from), to check for updates.
    pub fn sources(&self) -> Vec<(String, crate::extensions::install::Source)> {
        self.found
            .iter()
            .filter_map(|e| e.source.clone().filter(|s| s.is_github()).map(|s| (e.id().to_string(), s)))
            .collect()
    }

    /// One downloaded and read: Settings shows what it can do until you install it or not. Returns
    /// the one that was waiting before, if any (its download is to be thrown away).
    pub fn set_review(&mut self, st: Staged) -> Option<Staged> {
        self.review.replace(st)
    }

    /// The one waiting for your answer, taken (to install it, or throw it away).
    pub fn take_review(&mut self) -> Option<Staged> {
        self.review.take()
    }

    /// The folder of the one waiting for your answer (to read its files).
    pub fn review_dir(&self) -> Option<&Path> {
        self.review.as_ref().map(|st| st.dir.as_path())
    }

    /// `id` is being installed because you trusted it on its review (`turn_on`: and asked for it
    /// to be turned on once it's in).
    pub fn set_after_review(&mut self, id: &str, turn_on: bool) {
        self.after_review = Some((id.to_string(), turn_on));
    }

    /// An install finished (one runs at a time), `id` if it went in: whether it came from its
    /// review, and if so whether to turn it on. Forgotten either way.
    pub fn take_after_review(&mut self, id: &str) -> Option<bool> {
        match self.after_review.take() {
            Some((x, on)) if x == id => Some(on),
            _ => None,
        }
    }

    /// Turned on for the first time: from now on it's trusted (Settings asked before).
    pub fn mark_trusted(&mut self, id: &str) {
        if let Some(e) = self.found.iter_mut().find(|e| e.id() == id) {
            if let Some(src) = e.source.as_mut().filter(|s| !s.trusted) {
                src.trusted = true;
                crate::extensions::install::save_source(&e.dir, src);
            }
        }
    }

    pub fn installed_root(&self) -> &Path {
        &self.installed_root
    }

    /// Looks for extensions again (installed or development folders added, removed or changed).
    pub fn rescan(&mut self, s: &AppSettings) {
        // extensions off (`extensions:enabled`): none is looked for, so none loads or shows
        if !s.ext_enabled {
            self.found.clear();
            return;
        }
        let dev: Vec<PathBuf> = s.ext_dev.iter().map(|d| PathBuf::from(d.trim())).filter(|d| !d.as_os_str().is_empty()).collect();
        self.found = registry::scan(&self.installed_root, &dev);
        let ids: Vec<String> = self.loaded(s).map(|e| e.id().to_string()).collect();
        for id in ids {
            if !self.data.contains_key(&id) {
                let d = store::load(&self.data_root, &id);
                self.data.insert(id, d);
            }
        }
    }

    pub fn found(&self) -> &[Ext] {
        &self.found
    }

    /// The loadable extension with this id.
    pub fn get(&self, id: &str) -> Option<&Ext> {
        self.found.iter().find(|e| e.id() == id && e.ok())
    }

    pub fn is_loaded(&self, s: &AppSettings, id: &str) -> bool {
        s.ext_load.iter().any(|x| x == id) && self.get(id).is_some()
    }

    /// The extensions that run: found, without a problem, and turned on.
    pub fn loaded<'a>(&'a self, s: &'a AppSettings) -> impl Iterator<Item = &'a Ext> + 'a {
        self.found.iter().filter(move |e| e.ok() && s.ext_load.iter().any(|x| x == e.id()))
    }

    /// The loaded extensions' pages, for the page registry.
    pub fn page_infos(&self, s: &AppSettings) -> Vec<PageInfo> {
        self.loaded(s)
            .filter_map(|e| {
                let p = e.manifest.page.as_ref()?;
                Some(PageInfo {
                    key: e.id().to_string(),
                    label: p.label.clone(),
                    glyph: p.icon.clone(),
                    height: p.height,
                    min_width: p.width,
                    keyboard: p.keyboard,
                    extension: e.id().to_string(),
                    load: p.load(),
                })
            })
            .collect()
    }

    /// A loaded extension's game by its key (`ext:<extension>/<game>`).
    pub fn game(&self, s: &AppSettings, key: &str) -> Option<(&Ext, &GameDecl)> {
        let (ext, game) = key.strip_prefix("ext:")?.split_once('/')?;
        let e = self.found.iter().find(|e| e.ok() && e.id() == ext && s.ext_load.iter().any(|x| x == ext))?;
        let g = e.manifest.games.iter().find(|g| g.id == game)?;
        Some((e, g))
    }

    /// The loaded extensions' Home tiles. One whose id the island or one of your commands already
    /// uses is left out (theirs wins).
    pub fn tiles(&self, s: &AppSettings) -> Vec<ExtTile> {
        let mut out: Vec<ExtTile> = Vec::new();
        for e in self.loaded(s) {
            for t in &e.manifest.tiles {
                let taken = HOME_SHORTCUT_CATALOG.iter().any(|(k, _, _)| *k == t.id)
                    || s.commands.contains_key(&t.id)
                    || out.iter().any(|o| o.key == t.id);
                if !taken {
                    out.push(ExtTile {
                        key: t.id.clone(),
                        label: t.label.clone(),
                        icon: t.icon.clone(),
                        ext: e.id().to_string(),
                        opens: t.opens.clone(),
                    });
                }
            }
        }
        out
    }

    /// Keeps `value` under `key` in a loaded extension's data (null removes it). False when it
    /// isn't loaded or nothing changed. Written a moment later (`flush`).
    pub fn set_store(&mut self, s: &AppSettings, id: &str, key: &str, value: Value) -> bool {
        if !self.is_loaded(s, id) || key.is_empty() || key.len() > 128 {
            return false;
        }
        let d = self.data.entry(id.to_string()).or_default();
        let changed = if value.is_null() {
            d.remove(key).is_some()
        } else if d.get(key) != Some(&value) {
            d.insert(key.to_string(), value);
            true
        } else {
            false
        };
        if changed {
            self.dirty.insert(id.to_string());
        }
        changed
    }

    pub fn store_of(&self, id: &str) -> Option<&Map<String, Value>> {
        self.data.get(id)
    }

    /// Writes the data that changed. An extension keeping more than its limit (`data.max_kb`):
    /// not written (its last good copy stays); those are returned (id, its limit in KB).
    pub fn flush(&mut self) -> Vec<(String, usize)> {
        let mut too_big = Vec::new();
        for id in std::mem::take(&mut self.dirty) {
            if let Some(d) = self.data.get(&id) {
                let max = self.max_bytes(&id);
                if !store::save(&self.data_root, &id, d, max) {
                    too_big.push((id, max / 1024));
                }
            }
        }
        too_big
    }

    /// The most this extension keeps (its manifest's `data.max_kb`, or the usual 256 KB).
    pub fn max_bytes(&self, id: &str) -> usize {
        self.found.iter().find(|e| e.id() == id).map_or(store::MAX_BYTES, |e| (e.manifest.data.max_kb as usize) * 1024)
    }

    /// How long after a change its data is written (its manifest's `data.save_ms`).
    pub fn save_delay_ms(&self, id: &str) -> u64 {
        self.found.iter().find(|e| e.id() == id).map_or(400, |e| e.manifest.data.save_ms as u64)
    }

    pub fn has_unsaved(&self) -> bool {
        !self.dirty.is_empty()
    }

    /// An extension's settings, each read as its type (missing or wrong: its default), and what
    /// was wrong with the config file's values.
    pub fn settings_of(&self, e: &Ext, s: &AppSettings) -> (Map<String, Value>, Vec<String>) {
        let raw = s.plugin_settings.get(e.id());
        let mut out = Map::new();
        let mut notes = Vec::new();
        for d in e.manifest.fields() {
            let (v, problem) = d.read(raw.and_then(|r| r.get(&d.key)).map(String::as_str));
            if let Some(p) = problem {
                notes.push(format!("plugin {{ {} {{ … }} }}: {}", e.id(), p));
            }
            out.insert(d.key.clone(), v);
        }
        (out, notes)
    }

    /// A setting changed in Settings → Extensions: kept in the settings (the config file gets it
    /// written back). False when there's no such setting.
    pub fn set_setting(&self, s: &mut AppSettings, id: &str, key: &str, value: &Value) -> bool {
        let Some(decl) = self.found.iter().find(|e| e.id() == id).and_then(|e| e.manifest.fields().find(|d| d.key == key))
        else {
            return false;
        };
        let written = decl.format(value);
        // read back the way the config file would be, so a value out of range is kept in range
        let (v, _) = decl.read(Some(&written));
        let written = decl.format(&v);
        let entry = s.plugin_settings.entry(id.to_string()).or_default();
        if entry.get(key) == Some(&written) {
            return false;
        }
        entry.insert(key.to_string(), written);
        true
    }

    /// Turns an extension on or off. False when nothing changed (or it can't be loaded).
    pub fn set_loaded(&mut self, s: &mut AppSettings, id: &str, on: bool) -> bool {
        let has = s.ext_load.iter().any(|x| x == id);
        if on == has || (on && self.get(id).is_none()) {
            return false;
        }
        if on {
            s.ext_load.push(id.to_string());
            if !self.data.contains_key(id) {
                let d = store::load(&self.data_root, id);
                self.data.insert(id.to_string(), d);
            }
        } else {
            s.ext_load.retain(|x| x != id);
            if let Some(f) = s.ext_floats.get_mut(id) {
                f.open = false;
            }
        }
        true
    }

    /// Opens or closes a loaded extension's floating window. False when nothing changed.
    pub fn set_float_open(&self, s: &mut AppSettings, id: &str, on: bool) -> bool {
        if on && !self.loaded(s).any(|e| e.id() == id && e.manifest.float.is_some()) {
            return false;
        }
        let st = s.ext_floats.entry(id.to_string()).or_default();
        if st.open == on {
            return false;
        }
        st.open = on;
        if on {
            st.tucked = false;
        }
        true
    }

    pub fn float_open(&self, s: &AppSettings, id: &str) -> bool {
        s.ext_floats.get(id).is_some_and(|f| f.open) && self.loaded(s).any(|e| e.id() == id && e.manifest.float.is_some())
    }

    /// Its files changed: build its QML again.
    pub fn bump(&mut self, id: &str) {
        *self.revs.entry(id.to_string()).or_insert(0) += 1;
    }

    fn rev(&self, id: &str) -> u32 {
        self.revs.get(id).copied().unwrap_or(0)
    }

    /// The loaded extensions being developed, with their folders (their files are watched).
    pub fn dev_folders(&self, s: &AppSettings) -> Vec<(String, PathBuf)> {
        // reload on save off (`extensions:watch`): nothing is watched
        if !s.ext_watch {
            return Vec::new();
        }
        self.found
            .iter()
            .filter(|e| e.dev && e.ok() && s.ext_load.iter().any(|x| x == e.id()))
            .map(|e| (e.id().to_string(), e.dir.clone()))
            .collect()
    }

    /// The Extensions slice.
    pub fn slice(&self, s: &AppSettings) -> Value {
        let mut list = Vec::new();
        let mut info = Map::new();
        let mut pages = Vec::new();
        let mut floats = Vec::new();
        let mut games = Vec::new();
        for e in &self.found {
            let id = e.id();
            let loaded = e.ok() && s.ext_load.iter().any(|x| x == id);
            let (values, notes) = if e.ok() { self.settings_of(e, s) } else { (Map::new(), Vec::new()) };
            let settings: Vec<Value> = e.manifest.settings.iter().map(|d| setting_row(d, values.get(&d.key))).collect();
            let m = &e.manifest;
            // its picture: an image in its folder, or a FluentIcon name
            let (icon, icon_url) = if crate::extensions::manifest::icon_is_file(&m.icon) && e.ok() {
                (String::new(), e.url(&m.icon))
            } else {
                (if m.icon.is_empty() { "extension".to_string() } else { m.icon.clone() }, String::new())
            };
            list.push(json!({
                "id": id,
                "name": e.manifest.name,
                "version": e.manifest.version,
                "author": e.manifest.author,
                "description": e.manifest.description,
                "repo": e.manifest.repo,
                "folder": e.dir.to_string_lossy(),
                "dev": e.dev,
                "ok": e.ok(),
                "loaded": loaded,
                "problems": e.problems,
                "notes": notes,
                "contributes": e.manifest.contributes(),
                // what it adds, for its row's badges
                "adds": {
                    "page": m.page.is_some(),
                    "float": m.float.is_some(),
                    "games": m.games.len(),
                    "tiles": m.tiles.len(),
                    "helper": m.helper.is_some(),
                },
                "icon": icon,
                "iconUrl": icon_url,
                // its settings (with the group titles between them, `kind: "group"`), and its own
                // settings page (`prefs`), built only while it's on
                "settings": settings,
                "hasPrefs": e.ok() && !m.prefs.is_empty(),
                "prefs": if loaded && !m.prefs.is_empty() { e.url(&m.prefs) } else { String::new() },
                "rev": self.rev(id),
                // installed from GitHub: from where, whether it was ever turned on, a newer version
                "source": e.source.as_ref().map(|s| s.describe()).unwrap_or_default(),
                "trusted": e.source.as_ref().map_or(true, |s| s.trusted),
                // what a read of it found when it was installed (its details show it)
                "access": e.source.as_ref().and_then(|s| s.access.as_ref()).map(|a| access_rows(a, &[])).unwrap_or_default(),
                "update": self.updates.get(id).cloned().unwrap_or_default(),
                // installed: deleted; being written: taken off the list (its folder stays)
                "removable": true,
                // being written, in the extensions folder itself (Settings' Make one): off the
                // list, it's found there under Installed
                "inInstalled": e.dev && e.dir.starts_with(&self.installed_root),
                "api": e.manifest.api,
                // its helper program, if it has one (the controller adds `status`)
                "helper": e.manifest.helper.as_ref().map(|h| json!({
                    "run": h.run, "start": h.start, "stopAfter": h.stop_after, "restarts": h.restarts,
                })),
                // how its page loads (its manifest, the user's `pages:build` … over it), and what
                // it may keep
                "pageLoad": e.manifest.page.as_ref().map(|p| crate::features::pages::with_user_load(id, p.load(), s).to_json()),
                "data": { "maxKb": e.manifest.data.max_kb, "saveMs": e.manifest.data.save_ms },
                "resizable": e.manifest.float.as_ref().map(|f| f.resizable),
            }));
            if !loaded {
                continue;
            }
            let rev = self.rev(id);
            info.insert(
                id.to_string(),
                json!({
                    "name": e.manifest.name,
                    "version": e.manifest.version,
                    "dir": file_url(&e.dir),
                    "settings": values,
                    "store": self.data.get(id).cloned().unwrap_or_default(),
                    "rev": rev,
                }),
            );
            if let Some(p) = &e.manifest.page {
                pages.push(json!({ "key": id, "url": e.url(&p.file), "rev": rev, "dev": e.dev }));
            }
            if let Some(f) = &e.manifest.float {
                let st = s.ext_floats.get(id).cloned().unwrap_or_default();
                floats.push(json!({
                    "id": id,
                    "title": e.manifest.name,
                    "url": e.url(&f.file),
                    "open": st.open,
                    "w": if st.w > 0 { st.w as f64 } else { f.width },
                    "h": if st.h > 0 { st.h as f64 } else { f.height },
                    "x": st.x,
                    "y": st.y,
                    "tuck": f.tuck,
                    "resizable": f.resizable,
                    "tucked": st.tucked,
                    "edge": st.edge,
                    "tabX": st.tab_x,
                    "tabY": st.tab_y,
                    "rev": rev,
                }));
            }
            for g in &e.manifest.games {
                let key = game_key(id, &g.id);
                games.push(json!({
                    "key": key,
                    "ext": id,
                    "id": g.id,
                    "title": g.title,
                    "sub": g.sub,
                    "url": e.url(&g.stage),
                    "height": g.height,
                    "color": g.color,
                    "icon": g.icon,
                    "best": s.game_best.get(&key).copied().unwrap_or(0),
                    "rev": rev,
                }));
            }
        }
        json!({
            "list": list,
            "ext": info,
            "pages": pages,
            "floats": floats,
            "games": games,
            "folder": self.installed_root.to_string_lossy(),
            "install": { "busy": self.busy, "note": self.note.0, "error": self.note.1, "origin": self.origin },
            // extensions:debug (errors pop up, helpers' messages logged, reload buttons)
            "debug": s.ext_debug,
            // the switches: extensions at all, helper programs, GitHub, reload on save
            "enabled": s.ext_enabled,
            "helpers": s.ext_helpers,
            "github": s.ext_github,
            "watch": s.ext_watch,
            // Settings opens this one's details (`n` counts the asks)
            "show": { "id": self.show.0, "n": self.show.1, "tab": self.show.2 },
            // one downloaded and read, waiting for you to trust it or not
            "review": self.review.as_ref().map(review_row).unwrap_or(Value::Null),
        })
    }
}

/// What a read of an extension found, for Settings (`new`: the copy it replaces didn't have it).
fn access_rows(a: &Access, new: &[String]) -> Vec<Value> {
    a.items
        .iter()
        .map(|f| json!({ "key": f.key, "level": f.level, "title": f.title, "detail": f.detail, "at": f.at, "new": new.contains(&f.key) }))
        .collect()
}

/// The one waiting for your answer, as Settings shows it: who it is, from where, and what it can do.
fn review_row(st: &Staged) -> Value {
    let m = &st.manifest;
    let src = &st.src;
    let (icon, icon_url) = if crate::extensions::manifest::icon_is_file(&m.icon) {
        (String::new(), file_url(&st.dir.join(&m.icon)))
    } else {
        (if m.icon.is_empty() { "extension".to_string() } else { m.icon.clone() }, String::new())
    };
    // its code on GitHub, as it was fetched (a branch: at that commit; a folder: none)
    let web = if !src.is_github() {
        String::new()
    } else if src.from == "branch" && !src.commit.is_empty() {
        let mut u = format!("https://github.com/{}/tree/{}", src.repo, src.commit);
        if !src.path.is_empty() {
            u = format!("{}/{}", u, src.path);
        }
        u
    } else {
        format!("https://github.com/{}/releases/latest", src.repo)
    };
    json!({
        "id": m.id,
        "name": m.name,
        "version": if src.version.is_empty() { m.version.clone() } else { src.version.clone() },
        "author": m.author,
        "description": m.description,
        "source": src.describe(),
        "from": src.from,
        "commit": src.commit.chars().take(7).collect::<String>(),
        "web": web,
        "update": st.installed.is_some(),
        "oldVersion": st.installed.as_ref().map(|s| s.version.clone()).unwrap_or_default(),
        "level": st.access.level(),
        "items": access_rows(&st.access, &st.new_findings()),
        "files": st.access.files,
        "read": st.access.read,
        "lines": st.access.lines,
        "adds": {
            "page": m.page.is_some(),
            "float": m.float.is_some(),
            "games": m.games.len(),
            "tiles": m.tiles.len(),
            "helper": m.helper.is_some(),
        },
        "icon": icon,
        "iconUrl": icon_url,
        "folder": st.dir.to_string_lossy(),
    })
}

/// A setting's row on its page in Settings → Extensions (a group's title: `kind: "group"`).
fn setting_row(d: &SettingDecl, value: Option<&Value>) -> Value {
    if d.is_group() {
        return json!({ "kind": "group", "label": d.group, "desc": d.desc });
    }
    json!({
        "key": d.key,
        "kind": d.kind,
        "label": if d.label.is_empty() { d.key.clone() } else { d.label.clone() },
        "desc": d.desc,
        "value": value.cloned().unwrap_or_else(|| d.default_value()),
        "default": d.default_value(),
        "min": d.min,
        "max": d.max,
        "step": d.step,
        "choices": d.choices.iter().map(|c| json!({ "value": c.value, "label": c.label })).collect::<Vec<_>>(),
        "style": d.style,
        "unit": d.unit,
        "placeholder": d.placeholder,
        // shown while `key` is `value` (`equal`) or isn't
        "showIf": d.show_if().map(|(k, v, eq)| json!({ "key": k, "value": v, "equal": eq })),
        "filter": d.filter,
    })
}

/// Takes a development folder out of `extensions:dev` (however it was written there: case, a
/// slash at the end). True when it was there.
pub fn forget_dev_folder(s: &mut AppSettings, dir: &Path) -> bool {
    let norm = |p: &str| p.trim().trim_end_matches(['\\', '/']).replace('/', "\\").to_lowercase();
    let want = norm(&dir.to_string_lossy());
    let before = s.ext_dev.len();
    s.ext_dev.retain(|d| norm(d) != want);
    s.ext_dev.len() != before
}

/// Where a floating window was left (from its window's own report). Sizes are kept in range.
pub fn set_float_geom(s: &mut AppSettings, id: &str, x: i32, y: i32, w: i32, h: i32) {
    let st: &mut ExtFloatState = s.ext_floats.entry(id.to_string()).or_default();
    st.x = x;
    st.y = y;
    st.w = w.clamp(160, 1600);
    st.h = h.clamp(120, 1600);
}

/// Tucked into an edge tab (or the tab moved), or back out.
pub fn set_float_tuck(s: &mut AppSettings, id: &str, tucked: bool, edge: i32, tab_x: i32, tab_y: i32) {
    let st = s.ext_floats.entry(id.to_string()).or_default();
    st.tucked = tucked;
    if tucked {
        st.edge = edge.clamp(0, 1);
        st.tab_x = tab_x;
        st.tab_y = tab_y;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn setup(name: &str) -> (PathBuf, PathBuf, PathBuf) {
        let root = std::env::temp_dir().join(format!("flux-ext-feature-{}-{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let inst = root.join("extensions");
        let d = inst.join("snake");
        fs::create_dir_all(&d).unwrap();
        fs::write(
            d.join("extension.json"),
            r#"{ "id": "snake", "name": "Snake", "api": 1,
                 "page": { "file": "Page.qml", "height": 230, "keyboard": true },
                 "float": { "file": "Float.qml" },
                 "games": [ { "id": "classic", "stage": "Snake.qml", "height": 260 } ],
                 "tiles": [ { "id": "snake", "opens": "page" }, { "id": "search", "opens": "float" } ],
                 "settings": [ { "key": "speed", "type": "int", "default": 8, "min": 4, "max": 16 } ] }"#,
        )
        .unwrap();
        for f in ["Page.qml", "Float.qml", "Snake.qml"] {
            fs::write(d.join(f), "import QtQuick\nItem {}").unwrap();
        }
        (root.clone(), inst, root.join("data"))
    }

    #[test]
    fn only_loaded_extensions_add_pages_games_tiles_and_windows() {
        let (root, inst, data) = setup("load");
        let mut s = AppSettings::default();
        let mut x = Extensions::with_roots(&s, inst, data.clone());
        assert_eq!(x.found().len(), 1);
        assert!(x.page_infos(&s).is_empty(), "found but not turned on");
        assert!(x.set_loaded(&mut s, "snake", true));
        assert!(!x.set_loaded(&mut s, "snake", true));
        assert!(!x.set_loaded(&mut s, "nope", true));
        let pages = x.page_infos(&s);
        assert_eq!((pages[0].key.as_str(), pages[0].height, pages[0].keyboard), ("snake", 230.0, true));
        assert!(x.game(&s, "ext:snake/classic").is_some());
        assert!(x.game(&s, "ext:snake/other").is_none());
        // the island's own "search" tile wins
        assert_eq!(x.tiles(&s).iter().map(|t| t.key.as_str()).collect::<Vec<_>>(), ["snake"]);
        assert!(x.set_float_open(&mut s, "snake", true));
        assert!(x.float_open(&s, "snake"));
        // its data: kept, written a moment later, read back next time
        assert!(x.set_store(&s, "snake", "best", Value::from(12)));
        assert!(!x.set_store(&s, "snake", "best", Value::from(12)));
        assert!(x.has_unsaved());
        assert!(x.flush().is_empty());
        let again = Extensions::with_roots(&s, root.join("extensions"), data.clone());
        assert_eq!(again.store_of("snake").and_then(|d| d.get("best")), Some(&Value::from(12)));
        // its own limit (data.max_kb, default 256): over it, not written, and said
        assert_eq!(x.max_bytes("snake"), 256 * 1024);
        assert_eq!(x.save_delay_ms("snake"), 400);
        assert!(x.set_store(&s, "snake", "big", Value::String("x".repeat(300 * 1024))));
        assert_eq!(x.flush(), vec![("snake".to_string(), 256)]);
        assert!(x.set_store(&s, "snake", "big", Value::Null));
        // extensions off: nothing found, nothing loaded
        s.ext_enabled = false;
        x.rescan(&s);
        assert!(x.found().is_empty() && x.page_infos(&s).is_empty() && x.game(&s, "ext:snake/classic").is_none());
        s.ext_enabled = true;
        x.rescan(&s);
        assert_eq!(x.found().len(), 1);
        // reload on save off: no folder watched
        s.ext_watch = false;
        assert!(x.dev_folders(&s).is_empty());
        s.ext_watch = true;
        // turned off: its window closes, its page goes
        assert!(x.set_loaded(&mut s, "snake", false));
        assert!(!x.float_open(&s, "snake"));
        assert!(x.page_infos(&s).is_empty());
        assert!(!x.set_store(&s, "snake", "best", Value::from(1)));
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn a_folder_being_written_comes_off_the_list_however_it_was_written() {
        let mut s = AppSettings::default();
        s.ext_dev = vec![r"C:\Code\Comet\".into(), "c:/code/habits".into(), r"D:\other".into()];
        assert!(forget_dev_folder(&mut s, Path::new(r"C:\code\comet")));
        assert!(forget_dev_folder(&mut s, Path::new(r"C:\Code\Habits")));
        assert!(!forget_dev_folder(&mut s, Path::new(r"C:\Code\Habits")));
        assert_eq!(s.ext_dev, vec![r"D:\other".to_string()]);
    }

    #[test]
    fn settings_come_from_the_config_file_and_go_back_to_it() {
        let (root, inst, data) = setup("settings");
        let mut s = AppSettings::default();
        let mut x = Extensions::with_roots(&s, inst, data);
        x.set_loaded(&mut s, "snake", true);
        let e = x.get("snake").unwrap().clone();
        assert_eq!(x.settings_of(&e, &s).0.get("speed"), Some(&Value::from(8)));
        s.plugin_settings.entry("snake".into()).or_default().insert("speed".into(), "fast".into());
        let (v, notes) = x.settings_of(&e, &s);
        assert_eq!(v.get("speed"), Some(&Value::from(8)));
        assert!(notes[0].contains("isn't a whole number"));
        assert!(x.set_setting(&mut s, "snake", "speed", &Value::from(40)));
        assert_eq!(s.plugin_settings["snake"]["speed"], "16", "kept in range");
        assert!(!x.set_setting(&mut s, "snake", "nope", &Value::from(1)));
        let slice = x.slice(&s);
        assert_eq!(slice["ext"]["snake"]["settings"]["speed"], 16);
        assert_eq!(slice["games"][0]["key"], "ext:snake/classic");
        assert_eq!(slice["pages"][0]["key"], "snake");
        assert_eq!(slice["list"][0]["loaded"], true);
        let _ = fs::remove_dir_all(&root);
    }
}
