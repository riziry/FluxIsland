//! An extension's `extension.json`: who made it and what it adds to the island (a page, a floating
//! window, games, Home tiles, its own settings), read and checked. A manifest with a problem isn't
//! loaded; the problems show on its row in Settings → Extensions.

use serde::Deserialize;
use serde_json::Value;
use std::path::Path;

/// The extension API this build offers. A manifest asking for a higher one isn't loaded.
pub const API_VERSION: u32 = 1;

pub const FILE_NAME: &str = "extension.json";

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Manifest {
    pub id: String,
    pub name: String,
    pub version: String,
    pub api: u32,
    pub author: String,
    pub description: String,
    /// where it lives on GitHub ("owner/repo"), for people and later for updates
    pub repo: String,
    pub page: Option<PageDecl>,
    pub float: Option<FloatDecl>,
    pub games: Vec<GameDecl>,
    pub tiles: Vec<TileDecl>,
    pub settings: Vec<SettingDecl>,
    pub helper: Option<HelperDecl>,
    /// what it keeps (`ext.store`): how much, and how soon a change is written
    pub data: DataDecl,
}

/// `ext.store`'s limits (docs/extensions/performance.md).
#[derive(Clone, Debug, Deserialize)]
#[serde(default)]
pub struct DataDecl {
    /// the most it keeps, KB, 16..4096 (default 256)
    pub max_kb: f64,
    /// a change is written this long after the last one, ms, 100..10000 (default 400)
    pub save_ms: f64,
}

impl Default for DataDecl {
    fn default() -> Self {
        Self { max_kb: 256.0, save_ms: 400.0 }
    }
}

/// A program in any language that works with its QML (see `extensions::helper`).
#[derive(Clone, Debug, Deserialize)]
#[serde(default)]
pub struct HelperDecl {
    /// what to run, in the extension's folder: "node helper.js", "python helper.py", "helper.exe"
    pub run: String,
    /// "open": while its page / window / game is on screen (and `stop_after` after) · "always":
    /// while the extension is on
    pub start: String,
    /// `start: open`: it stops this many seconds after its UI was last on screen, 0..3600
    /// (default 60; 0: as soon as it's gone)
    pub stop_after: f64,
    /// it may stop by itself this many times in a minute before it's given up on, 1..20 (default 3)
    pub restarts: f64,
}

impl Default for HelperDecl {
    fn default() -> Self {
        Self { run: String::new(), start: "open".into(), stop_after: 60.0, restarts: 3.0 }
    }
}

/// A page in the open island's carousel.
#[derive(Clone, Debug, Deserialize)]
#[serde(default)]
pub struct PageDecl {
    /// its QML file, relative to the extension's folder
    pub file: String,
    /// the dock's name for it (default: the extension's name)
    pub label: String,
    /// a FluentIcon name (default: "extension")
    pub icon: String,
    /// the page's height, logical px, 120..560 (default 240)
    pub height: f64,
    /// the open island's width on it, 380..640 (0: the usual width)
    pub width: f64,
    /// it takes the keyboard as it opens (typing, keys for a game)
    pub keyboard: bool,
    /// when it's built: "near" (default: when the island is on it or next to it), "visit" (only
    /// when it's on screen), "start" (as the island starts)
    pub build: String,
    /// let go this many seconds after it was last on screen, 0..86400 (default 0: kept)
    pub release: f64,
    /// compiled ahead in the background (default true)
    pub preload: bool,
    /// built across frames rather than in one go (default true)
    #[serde(rename = "async")]
    pub async_build: bool,
}

impl Default for PageDecl {
    fn default() -> Self {
        Self {
            file: String::new(),
            label: String::new(),
            icon: String::new(),
            height: 0.0,
            width: 0.0,
            keyboard: false,
            build: "near".into(),
            release: 0.0,
            preload: true,
            async_build: true,
        }
    }
}

impl PageDecl {
    /// Its loading, as the island takes it (checked: `build` is one it knows).
    pub fn load(&self) -> crate::features::pages::PageLoad {
        use crate::features::pages::{Build, PageLoad};
        PageLoad {
            build: Build::parse(&self.build).unwrap_or(Build::Near),
            release: self.release.clamp(0.0, 86_400.0).round() as u32,
            preload: self.preload,
            async_build: self.async_build,
        }
    }
}

/// A floating window of its own (out on the desktop, tucked into an edge tab when pushed there).
#[derive(Clone, Debug, Deserialize)]
#[serde(default)]
pub struct FloatDecl {
    pub file: String,
    /// its size when first opened, 200..900 x 160..1200 (the user's resize is kept)
    pub width: f64,
    pub height: f64,
    /// pushed against a screen edge it tucks into a tab
    pub tuck: bool,
    /// the user can resize it by its edges (default true)
    pub resizable: bool,
}

impl Default for FloatDecl {
    fn default() -> Self {
        Self { file: String::new(), width: 320.0, height: 380.0, tuck: true, resizable: true }
    }
}

/// A game on the Games page.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct GameDecl {
    pub id: String,
    pub title: String,
    /// the line under the title on its card ("Eat & grow")
    pub sub: String,
    /// its QML file (a `GameStage`), relative to the extension's folder
    pub stage: String,
    /// the Games page's height while it's open, 160..560 (default 240)
    pub height: f64,
    /// its card's color (#rrggbb)
    pub color: String,
    /// a FluentIcon name for its card (default "games")
    pub icon: String,
}

/// A Home tile.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct TileDecl {
    pub id: String,
    pub label: String,
    pub icon: String,
    /// what a click opens: "page" | "float"
    pub opens: String,
}

/// One of its settings: a row in Settings → Extensions, and `plugin { <id> { key = value } }`.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct SettingDecl {
    pub key: String,
    /// "bool" | "int" | "number" | "choice" | "text"
    #[serde(rename = "type")]
    pub kind: String,
    pub label: String,
    pub desc: String,
    pub default: Value,
    pub min: Option<f64>,
    pub max: Option<f64>,
    pub step: Option<f64>,
    /// for "choice": the names it can be
    pub choices: Vec<String>,
}

/// Letters, digits and `-`, starting with a letter, at most 32.
pub fn valid_id(id: &str) -> bool {
    let mut cs = id.chars();
    matches!(cs.next(), Some(c) if c.is_ascii_lowercase())
        && id.len() <= 32
        && id.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
}

/// Names the island itself uses: a page, a Home tile, a hotkey action, or a word of its own.
pub fn reserved_id(id: &str) -> bool {
    crate::features::pages::ALL_PAGES.contains(&id)
        || crate::features::pages::HOME_SHORTCUT_CATALOG.iter().any(|(t, _, _)| *t == id)
        || crate::store::DEFAULT_HOTKEYS.iter().any(|(h, _, _)| h.eq_ignore_ascii_case(id))
        || matches!(id, "ext" | "extensions" | "plugin" | "island" | "pill" | "flux")
}

fn valid_key(k: &str) -> bool {
    !k.is_empty() && k.len() <= 32 && k.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_' || c == '-')
}

/// A file named in the manifest: relative, inside the folder, there, and a QML file.
fn check_file(dir: &Path, what: &str, rel: &str, problems: &mut Vec<String>) {
    let p = Path::new(rel);
    if rel.trim().is_empty() {
        problems.push(format!("{} has no `file`", what));
    } else if p.is_absolute() || p.components().any(|c| matches!(c, std::path::Component::ParentDir)) {
        problems.push(format!("{}: `{}` must be a file inside the extension's folder", what, rel));
    } else if !rel.to_ascii_lowercase().ends_with(".qml") {
        problems.push(format!("{}: `{}` isn't a .qml file", what, rel));
    } else if !dir.join(p).is_file() {
        problems.push(format!("{}: `{}` isn't there", what, rel));
    }
}

fn clamp_or(v: f64, lo: f64, hi: f64, default: f64) -> f64 {
    if v.is_finite() && v > 0.0 {
        v.clamp(lo, hi)
    } else {
        default
    }
}

impl Manifest {
    /// Reads `<dir>/extension.json` and checks it. Problems: it isn't loaded.
    pub fn read(dir: &Path) -> Result<Manifest, Vec<String>> {
        let path = dir.join(FILE_NAME);
        let raw = std::fs::read_to_string(&path).map_err(|_| vec![format!("no {} in the folder", FILE_NAME)])?;
        let mut m: Manifest = serde_json::from_str(raw.trim_start_matches('\u{feff}'))
            .map_err(|e| vec![format!("{} can't be read: {}", FILE_NAME, e)])?;
        let problems = m.check(dir);
        if problems.is_empty() {
            Ok(m)
        } else {
            Err(problems)
        }
    }

    /// Checks it against its folder, filling in defaults and keeping numbers in range.
    pub fn check(&mut self, dir: &Path) -> Vec<String> {
        let mut problems = Vec::new();
        if !valid_id(&self.id) {
            problems.push(format!(
                "`{}` can't be an id: lower-case letters, digits and -, starting with a letter",
                self.id
            ));
        } else if reserved_id(&self.id) {
            problems.push(format!("the id `{}` is taken by the island itself", self.id));
        }
        if self.name.trim().is_empty() {
            self.name = self.id.clone();
        }
        if self.api == 0 {
            problems.push("`api` is missing (1 for this version)".to_string());
        } else if self.api > API_VERSION {
            problems.push(format!(
                "needs a newer {} (extension API {}, this one has {})",
                env!("FLUX_APP_NAME"),
                self.api,
                API_VERSION
            ));
        }
        if let Some(p) = &mut self.page {
            check_file(dir, "page", &p.file, &mut problems);
            if p.label.trim().is_empty() {
                p.label = self.name.clone();
            }
            if p.icon.trim().is_empty() {
                p.icon = "extension".to_string();
            }
            p.height = clamp_or(p.height, 120.0, 560.0, 240.0);
            p.width = if p.width > 0.0 { p.width.clamp(380.0, 640.0) } else { 0.0 };
            if p.build.trim().is_empty() {
                p.build = "near".into();
            }
            if crate::features::pages::Build::parse(&p.build).is_none() {
                problems.push(format!("page: `build` is \"start\", \"near\" or \"visit\", not `{}`", p.build));
            }
            p.release = if p.release.is_finite() { p.release.clamp(0.0, 86_400.0) } else { 0.0 };
        }
        self.data.max_kb = clamp_or(self.data.max_kb, 16.0, 4096.0, 256.0);
        self.data.save_ms = clamp_or(self.data.save_ms, 100.0, 10_000.0, 400.0);
        if let Some(f) = &mut self.float {
            check_file(dir, "float", &f.file, &mut problems);
            f.width = clamp_or(f.width, 200.0, 900.0, 320.0);
            f.height = clamp_or(f.height, 160.0, 1200.0, 380.0);
        }
        let mut game_ids: Vec<String> = Vec::new();
        for g in &mut self.games {
            if !valid_key(&g.id) {
                problems.push(format!("a game's id `{}` can only have lower-case letters, digits, - and _", g.id));
            } else if game_ids.contains(&g.id) {
                problems.push(format!("two games are called `{}`", g.id));
            }
            game_ids.push(g.id.clone());
            check_file(dir, &format!("game `{}`", g.id), &g.stage, &mut problems);
            if g.title.trim().is_empty() {
                g.title = g.id.clone();
            }
            if g.icon.trim().is_empty() {
                g.icon = "games".to_string();
            }
            g.height = clamp_or(g.height, 160.0, 560.0, 240.0);
        }
        for t in &mut self.tiles {
            if !valid_key(&t.id) {
                problems.push(format!("a tile's id `{}` can only have lower-case letters, digits, - and _", t.id));
            }
            match t.opens.as_str() {
                "page" if self.page.is_none() => problems.push(format!("tile `{}` opens a page it doesn't have", t.id)),
                "float" if self.float.is_none() => {
                    problems.push(format!("tile `{}` opens a floating window it doesn't have", t.id))
                }
                "page" | "float" => {}
                other => problems.push(format!("tile `{}`: `opens` is \"page\" or \"float\", not `{}`", t.id, other)),
            }
            if t.label.trim().is_empty() {
                t.label = self.name.clone();
            }
            if t.icon.trim().is_empty() {
                t.icon = "extension".to_string();
            }
        }
        if let Some(h) = &mut self.helper {
            if h.run.trim().is_empty() {
                problems.push("helper has no `run`".into());
            }
            if h.start.is_empty() {
                h.start = "open".into();
            }
            if h.start != "open" && h.start != "always" {
                problems.push(format!("helper: `start` is \"open\" or \"always\", not `{}`", h.start));
            }
            h.stop_after = if h.stop_after.is_finite() { h.stop_after.clamp(0.0, 3600.0) } else { 60.0 };
            h.restarts = clamp_or(h.restarts, 1.0, 20.0, 3.0).round();
        }
        let mut keys: Vec<String> = Vec::new();
        for s in &self.settings {
            if !valid_key(&s.key) {
                problems.push(format!("a setting's key `{}` can only have lower-case letters, digits, - and _", s.key));
            } else if keys.contains(&s.key) {
                problems.push(format!("two settings are called `{}`", s.key));
            }
            keys.push(s.key.clone());
            match s.kind.as_str() {
                "bool" | "int" | "number" | "text" => {}
                "choice" if s.choices.is_empty() => problems.push(format!("setting `{}` is a choice with no `choices`", s.key)),
                "choice" => {}
                other => problems.push(format!(
                    "setting `{}`: `type` is bool, int, number, choice or text, not `{}`",
                    s.key, other
                )),
            }
        }
        problems
    }

    /// What it adds, in words, for its row in Settings ("a page · 2 games · a tile").
    pub fn contributes(&self) -> String {
        let mut parts: Vec<String> = Vec::new();
        if self.page.is_some() {
            parts.push("a page".into());
        }
        if self.float.is_some() {
            parts.push("a floating window".into());
        }
        match self.games.len() {
            0 => {}
            1 => parts.push("a game".into()),
            n => parts.push(format!("{} games", n)),
        }
        match self.tiles.len() {
            0 => {}
            1 => parts.push("a Home tile".into()),
            n => parts.push(format!("{} Home tiles", n)),
        }
        if let Some(h) = &self.helper {
            parts.push(format!("a helper program ({})", super::helper::split_command(&h.run).0));
        }
        parts.join(" · ")
    }
}

impl SettingDecl {
    /// A value as the config file has it, read the way this setting is: (the value, a problem).
    /// Missing or wrong: the default (and, when wrong, what was wrong).
    pub fn read(&self, raw: Option<&str>) -> (Value, Option<String>) {
        let Some(raw) = raw.map(str::trim).filter(|r| !r.is_empty()) else {
            return (self.default_value(), None);
        };
        let wrong = |what: &str| (self.default_value(), Some(format!("`{}` for {} isn't {}", raw, self.key, what)));
        match self.kind.as_str() {
            "bool" => match raw.to_ascii_lowercase().as_str() {
                "true" | "on" | "yes" | "1" => (Value::Bool(true), None),
                "false" | "off" | "no" | "0" => (Value::Bool(false), None),
                _ => wrong("true or false"),
            },
            "int" => match raw.parse::<f64>() {
                Ok(f) if f.is_finite() => (Value::from(self.clamp(f.round()) as i64), None),
                _ => wrong("a whole number"),
            },
            "number" => match raw.parse::<f64>() {
                Ok(f) if f.is_finite() => (Value::from(self.clamp(f)), None),
                _ => wrong("a number"),
            },
            "choice" => match self.choices.iter().find(|c| c.eq_ignore_ascii_case(raw)) {
                Some(c) => (Value::String(c.clone()), None),
                None => wrong(&format!("one of: {}", self.choices.join(" | "))),
            },
            _ => (Value::String(raw.to_string()), None),
        }
    }

    /// The default as its type: the manifest's, else false / the minimum or 0 / the first choice / "".
    pub fn default_value(&self) -> Value {
        match self.kind.as_str() {
            "bool" => Value::Bool(self.default.as_bool().unwrap_or(false)),
            "int" => Value::from(self.clamp(self.default.as_f64().unwrap_or(self.min.unwrap_or(0.0)).round()) as i64),
            "number" => Value::from(self.clamp(self.default.as_f64().unwrap_or(self.min.unwrap_or(0.0)))),
            "choice" => Value::String(
                self.default
                    .as_str()
                    .filter(|d| self.choices.iter().any(|c| c == d))
                    .map(str::to_string)
                    .or_else(|| self.choices.first().cloned())
                    .unwrap_or_default(),
            ),
            _ => Value::String(self.default.as_str().unwrap_or("").to_string()),
        }
    }

    fn clamp(&self, v: f64) -> f64 {
        let v = self.min.map_or(v, |lo| v.max(lo));
        self.max.map_or(v, |hi| v.min(hi))
    }

    /// A value from Settings as the config file writes it.
    pub fn format(&self, v: &Value) -> String {
        match v {
            Value::Bool(b) => if *b { "on".into() } else { "off".into() },
            Value::Number(n) => n.to_string(),
            Value::String(s) => s.clone(),
            _ => String::new(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn folder(name: &str, files: &[(&str, &str)]) -> std::path::PathBuf {
        let d = std::env::temp_dir().join(format!("flux-ext-manifest-{}-{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        for (f, text) in files {
            fs::write(d.join(f), text).unwrap();
        }
        d
    }

    #[test]
    fn a_good_manifest_is_read_with_its_defaults() {
        let d = folder(
            "good",
            &[
                ("extension.json", r#"{ "id": "snake", "api": 1,
                    "page": { "file": "Page.qml", "height": 9999 },
                    "games": [ { "id": "snake", "stage": "Snake.qml" } ],
                    "tiles": [ { "id": "snake", "opens": "page" } ],
                    "settings": [ { "key": "speed", "type": "int", "default": 5, "min": 1, "max": 10 } ] }"#),
                ("Page.qml", "import QtQuick\nItem {}"),
                ("Snake.qml", "import QtQuick\nItem {}"),
            ],
        );
        let m = Manifest::read(&d).expect("valid");
        assert_eq!(m.name, "snake");
        let p = m.page.as_ref().unwrap();
        assert_eq!((p.label.as_str(), p.icon.as_str(), p.height), ("snake", "extension", 560.0));
        assert_eq!(m.games[0].height, 240.0);
        assert_eq!(m.contributes(), "a page · a game · a Home tile");
        let s = &m.settings[0];
        assert_eq!(s.read(Some("7")), (Value::from(7), None));
        assert_eq!(s.read(Some("70")), (Value::from(10), None));
        assert_eq!(s.read(None), (Value::from(5), None));
        assert!(s.read(Some("fast")).1.is_some());
        // what a newcomer leaves out: the island's usual loading, data limits, helper timings
        assert_eq!(p.load(), crate::features::pages::PageLoad::default());
        assert_eq!((m.data.max_kb, m.data.save_ms), (256.0, 400.0));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn its_loading_data_and_helper_knobs_are_read_and_kept_in_range() {
        use crate::features::pages::{Build, PageLoad};
        let d = folder(
            "knobs",
            &[
                ("extension.json", r#"{ "id": "tuned", "api": 1,
                    "page": { "file": "Page.qml", "build": "visit", "release": 90, "preload": false, "async": false },
                    "float": { "file": "Page.qml", "resizable": false },
                    "data": { "max_kb": 99999, "save_ms": 5 },
                    "helper": { "run": "node h.js", "stop_after": 0, "restarts": 50 } }"#),
                ("Page.qml", "import QtQuick\nItem {}"),
            ],
        );
        let m = Manifest::read(&d).expect("valid");
        assert_eq!(m.page.as_ref().unwrap().load(), PageLoad { build: Build::Visit, release: 90, preload: false, async_build: false });
        assert!(!m.float.as_ref().unwrap().resizable);
        assert_eq!((m.data.max_kb, m.data.save_ms), (4096.0, 100.0));
        let h = m.helper.as_ref().unwrap();
        assert_eq!((h.stop_after, h.restarts), (0.0, 20.0));
        let _ = fs::remove_dir_all(&d);
        let d = folder("knobs-bad", &[("extension.json", r#"{ "id": "tuned", "api": 1, "page": { "file": "Page.qml", "build": "later" } }"#), ("Page.qml", "x")]);
        assert!(Manifest::read(&d).err().unwrap_or_default().join(" ").contains("`build`"));
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn problems_keep_an_extension_out() {
        let bad = |json: &str| {
            let d = folder("bad", &[("extension.json", json), ("Page.qml", "x")]);
            let r = Manifest::read(&d).err().unwrap_or_default();
            let _ = fs::remove_dir_all(&d);
            r.join(" | ")
        };
        assert!(bad(r#"{ "id": "Snake", "api": 1 }"#).contains("can't be an id"));
        assert!(bad(r#"{ "id": "media", "api": 1 }"#).contains("taken by the island"));
        assert!(bad(r#"{ "id": "snake", "api": 99 }"#).contains("needs a newer"));
        assert!(bad(r#"{ "id": "snake" }"#).contains("`api` is missing"));
        assert!(bad(r#"{ "id": "snake", "api": 1, "page": { "file": "Gone.qml" } }"#).contains("isn't there"));
        assert!(bad(r#"{ "id": "snake", "api": 1, "page": { "file": "../x.qml" } }"#).contains("inside the extension's folder"));
        assert!(bad(r#"{ "id": "snake", "api": 1, "tiles": [ { "id": "t", "opens": "float" } ] }"#).contains("doesn't have"));
        assert!(bad(r#"{ "id": "snake", "api": 1, "settings": [ { "key": "x", "type": "color" } ] }"#).contains("`type`"));
        assert!(bad("not json").contains("can't be read"));
        assert!(valid_id("my-ext2") && !valid_id("2ext") && !valid_id("a_b") && !valid_id(""));
    }
}
