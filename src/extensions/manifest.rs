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
    /// its settings, and the group titles between them (docs/extensions/settings.md)
    pub settings: Vec<SettingDecl>,
    /// its own settings page (a QML file whose root is a `SettingsPage`), shown in Settings →
    /// Extensions → it, instead of the page built from `settings`
    pub prefs: String,
    /// its picture in Settings: a FluentIcon name ("games") or an image in its folder ("icon.png")
    pub icon: String,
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

/// One entry of its `settings`: a setting (a row on its page in Settings → Extensions, and
/// `plugin { <id> { key = value } }` in the config file), or, with `group` and no `key`, the title
/// of the settings after it (a card of their own).
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct SettingDecl {
    pub key: String,
    /// "bool" | "int" | "number" | "choice" | "text" | "color" | "folder" | "file" | "list"
    #[serde(rename = "type")]
    pub kind: String,
    pub label: String,
    pub desc: String,
    pub default: Value,
    pub min: Option<f64>,
    pub max: Option<f64>,
    pub step: Option<f64>,
    /// for "choice": what it can be, each a string or `{ "value", "label" }`
    pub choices: Vec<Choice>,
    /// a group's title (an entry with no `key`): the settings after it, up to the next, are a
    /// card of their own
    pub group: String,
    /// how it's shown: "slider" (int, number; needs `min` and `max`), "segments" or "menu"
    /// (choice). Empty: a stepper; segments for up to 4 short choices, else a menu
    pub style: String,
    /// after a number ("s", "%", "px")
    pub unit: String,
    /// text, list, folder, file: what an empty box says
    pub placeholder: String,
    /// shown only while another setting is so: "walls", "!walls", "mode=hard", "mode!=easy"
    pub show_if: String,
    /// file: the files it offers, "Images | *.png;*.jpg" (empty: any)
    pub filter: String,
}

/// One of a choice setting's options: what's kept and what's shown.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Choice {
    pub value: String,
    pub label: String,
}

impl<'de> Deserialize<'de> for Choice {
    fn deserialize<D: serde::Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
        #[derive(Deserialize)]
        #[serde(untagged)]
        enum In {
            Plain(String),
            Full {
                value: String,
                #[serde(default)]
                label: String,
            },
        }
        Ok(match In::deserialize(d)? {
            In::Plain(value) => Choice { value, label: String::new() },
            In::Full { value, label } => Choice { value, label },
        })
    }
}

/// The kinds a setting can be.
pub const SETTING_KINDS: &[&str] = &["bool", "int", "number", "choice", "text", "color", "folder", "file", "list"];

/// `#rgb`, `#rrggbb` or `#aarrggbb` (Qt's order), as lower-case `#rrggbb` / `#aarrggbb`.
pub fn normalize_color(raw: &str) -> Option<String> {
    let hex = raw.trim().strip_prefix('#')?;
    if !hex.chars().all(|c| c.is_ascii_hexdigit()) {
        return None;
    }
    let hex = hex.to_ascii_lowercase();
    match hex.len() {
        3 => Some(format!("#{}", hex.chars().flat_map(|c| [c, c]).collect::<String>())),
        6 | 8 => Some(format!("#{}", hex)),
        _ => None,
    }
}

/// "speed" → "Speed"
fn capitalized(s: &str) -> String {
    let mut cs = s.chars();
    match cs.next() {
        Some(c) => c.to_uppercase().chain(cs).collect(),
        None => String::new(),
    }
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

/// Its `icon` names an image file (not a FluentIcon name).
pub fn icon_is_file(icon: &str) -> bool {
    let l = icon.to_ascii_lowercase();
    [".png", ".svg", ".jpg", ".jpeg", ".webp", ".ico"].iter().any(|x| l.ends_with(x))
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
        if !self.prefs.trim().is_empty() {
            check_file(dir, "prefs", &self.prefs, &mut problems);
        }
        if self.icon.trim().is_empty() {
            self.icon = "extension".to_string();
        } else if icon_is_file(&self.icon) {
            let p = Path::new(&self.icon);
            if p.is_absolute() || p.components().any(|c| matches!(c, std::path::Component::ParentDir)) || !dir.join(p).is_file() {
                problems.push(format!("icon: `{}` isn't an image inside the extension's folder", self.icon));
            }
        }
        self.check_settings(&mut problems);
        problems
    }

    /// Its settings: keys, kinds, how they're shown, and what they hang on.
    fn check_settings(&mut self, problems: &mut Vec<String>) {
        let all: Vec<(String, String)> =
            self.settings.iter().filter(|s| !s.is_group()).map(|s| (s.key.clone(), s.kind.clone())).collect();
        let mut keys: Vec<String> = Vec::new();
        for s in &mut self.settings {
            if s.is_group() {
                continue;
            }
            if !valid_key(&s.key) {
                problems.push(format!("a setting's key `{}` can only have lower-case letters, digits, - and _", s.key));
            } else if keys.contains(&s.key) {
                problems.push(format!("two settings are called `{}`", s.key));
            }
            keys.push(s.key.clone());
            if !s.group.is_empty() {
                problems.push(format!(
                    "setting `{}`: a group is an entry of its own, before its settings: {{ \"group\": \"{}\" }}",
                    s.key, s.group
                ));
            }
            if !SETTING_KINDS.contains(&s.kind.as_str()) {
                problems.push(format!("setting `{}`: `type` is one of {}, not `{}`", s.key, SETTING_KINDS.join(", "), s.kind));
            }
            if s.kind == "choice" {
                if s.choices.is_empty() {
                    problems.push(format!("setting `{}` is a choice with no `choices`", s.key));
                }
                for c in &mut s.choices {
                    if c.label.trim().is_empty() {
                        c.label = capitalized(&c.value);
                    }
                }
            }
            match (s.style.as_str(), s.kind.as_str()) {
                ("", _) => {}
                ("slider", "int" | "number") if s.min.is_some() && s.max.is_some() => {}
                ("slider", "int" | "number") => problems.push(format!("setting `{}`: a slider needs `min` and `max`", s.key)),
                ("segments" | "menu", "choice") => {}
                (style, kind) => problems.push(format!("setting `{}`: a {} can't be shown as `{}`", s.key, kind, style)),
            }
            if s.kind == "color" {
                if let Some(d) = s.default.as_str().filter(|d| !d.is_empty()) {
                    if normalize_color(d).is_none() {
                        problems.push(format!("setting `{}`: its default `{}` isn't a color like #ff8800", s.key, d));
                    }
                }
            }
            if !s.show_if.trim().is_empty() {
                match s.show_if() {
                    Some((k, _, _)) if k == s.key => {
                        problems.push(format!("setting `{}`: `show_if` can't hang on itself", s.key))
                    }
                    Some((k, _, _)) if all.iter().any(|(key, _)| *key == k) => {}
                    _ => problems.push(format!(
                        "setting `{}`: `show_if` names a setting it doesn't have (`{}`)",
                        s.key, s.show_if
                    )),
                }
            }
        }
    }

    /// Its settings without the group titles.
    pub fn fields(&self) -> impl Iterator<Item = &SettingDecl> {
        self.settings.iter().filter(|s| !s.is_group())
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
    /// A group's title, not a setting.
    pub fn is_group(&self) -> bool {
        self.key.is_empty() && !self.group.is_empty()
    }

    /// `show_if`, read: (the setting it hangs on, the value it wants, whether it wants it to be
    /// that (`=`) or not (`!=`, `!`)). A bare key wants it on.
    pub fn show_if(&self) -> Option<(String, String, bool)> {
        let t = self.show_if.trim();
        if t.is_empty() {
            return None;
        }
        let (k, v, eq) = if let Some((k, v)) = t.split_once("!=") {
            (k, v, false)
        } else if let Some((k, v)) = t.split_once('=') {
            (k, v, true)
        } else if let Some(k) = t.strip_prefix('!') {
            (k, "true", false)
        } else {
            (t, "true", true)
        };
        let k = k.trim();
        (!k.is_empty()).then(|| (k.to_string(), v.trim().to_string(), eq))
    }

    /// Left empty in the config file, it's nothing (not its default): words, paths, a list, a color.
    fn can_be_empty(&self) -> bool {
        matches!(self.kind.as_str(), "text" | "folder" | "file" | "list" | "color")
    }

    /// A value as the config file has it, read the way this setting is: (the value, a problem).
    /// Missing or wrong: the default (and, when wrong, what was wrong). Empty: nothing, for the
    /// kinds that can be nothing.
    pub fn read(&self, raw: Option<&str>) -> (Value, Option<String>) {
        let Some(raw) = raw.map(str::trim) else {
            return (self.default_value(), None);
        };
        if raw.is_empty() {
            let v = match self.kind.as_str() {
                "list" => Value::Array(Vec::new()),
                _ if self.can_be_empty() => Value::String(String::new()),
                _ => self.default_value(),
            };
            return (v, None);
        }
        let wrong = |what: &str| (self.default_value(), Some(format!("`{}` for {} isn't {}", raw, self.key, what)));
        match self.kind.as_str() {
            "color" => match normalize_color(raw) {
                Some(c) => (Value::String(c), None),
                None => wrong("a color like #ff8800"),
            },
            "list" => (Value::Array(split_list(raw).into_iter().map(Value::String).collect()), None),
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
            "choice" => match self.choices.iter().find(|c| c.value.eq_ignore_ascii_case(raw)) {
                Some(c) => (Value::String(c.value.clone()), None),
                None => wrong(&format!(
                    "one of: {}",
                    self.choices.iter().map(|c| c.value.as_str()).collect::<Vec<_>>().join(" | ")
                )),
            },
            _ => (Value::String(raw.to_string()), None),
        }
    }

    /// The default as its type: the manifest's, else false / the minimum or 0 / the first choice /
    /// "" / an empty list.
    pub fn default_value(&self) -> Value {
        match self.kind.as_str() {
            "bool" => Value::Bool(self.default.as_bool().unwrap_or(false)),
            "int" => Value::from(self.clamp(self.default.as_f64().unwrap_or(self.min.unwrap_or(0.0)).round()) as i64),
            "number" => Value::from(self.clamp(self.default.as_f64().unwrap_or(self.min.unwrap_or(0.0)))),
            "choice" => Value::String(
                self.default
                    .as_str()
                    .filter(|d| self.choices.iter().any(|c| c.value == *d))
                    .map(str::to_string)
                    .or_else(|| self.choices.first().map(|c| c.value.clone()))
                    .unwrap_or_default(),
            ),
            "color" => Value::String(self.default.as_str().and_then(normalize_color).unwrap_or_default()),
            "list" => Value::Array(match &self.default {
                Value::Array(a) => a.iter().filter_map(|v| v.as_str()).map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).map(Value::String).collect(),
                Value::String(s) => split_list(s).into_iter().map(Value::String).collect(),
                _ => Vec::new(),
            }),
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
            // a list: its items, comma-separated (an item can't hold a comma)
            Value::Array(a) => a
                .iter()
                .filter_map(|x| x.as_str())
                .map(|x| x.replace(',', " ").trim().to_string())
                .filter(|x| !x.is_empty())
                .collect::<Vec<_>>()
                .join(", "),
            _ => String::new(),
        }
    }
}

/// "a, b ,, c" → ["a", "b", "c"]
fn split_list(raw: &str) -> Vec<String> {
    raw.split(',').map(str::trim).filter(|x| !x.is_empty()).map(str::to_string).collect()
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
    fn groups_kinds_styles_and_show_if_are_read() {
        let d = folder(
            "rich",
            &[
                ("extension.json", r##"{ "id": "rich", "api": 1, "prefs": "Prefs.qml", "icon": "icon.png",
                    "settings": [
                        { "group": "Game", "desc": "How it plays" },
                        { "key": "speed", "type": "int", "style": "slider", "min": 1, "max": 10, "default": 4, "unit": "/s" },
                        { "key": "walls", "type": "bool" },
                        { "key": "mode", "type": "choice", "choices": ["easy", { "value": "hard", "label": "Very hard" }], "show_if": "walls" },
                        { "group": "Look" },
                        { "key": "tint", "type": "color", "default": "#F80" },
                        { "key": "words", "type": "list", "default": ["a", " b "] },
                        { "key": "repo", "type": "folder", "show_if": "mode!=easy" }
                    ] }"##),
                ("Prefs.qml", "import QtQuick\nItem {}"),
                ("icon.png", "png"),
            ],
        );
        let m = Manifest::read(&d).expect("valid");
        assert_eq!(m.settings.len(), 8);
        assert_eq!(m.fields().count(), 6);
        assert!(m.settings[0].is_group() && m.settings[4].is_group());
        let get = |k: &str| m.fields().find(|s| s.key == k).unwrap().clone();
        // a choice's labels: given, or its value capitalized
        let mode = get("mode");
        assert_eq!(mode.choices.iter().map(|c| c.label.as_str()).collect::<Vec<_>>(), ["Easy", "Very hard"]);
        assert_eq!(mode.read(Some("HARD")), (Value::from("hard"), None));
        assert_eq!(mode.show_if(), Some(("walls".into(), "true".into(), true)));
        assert_eq!(get("repo").show_if(), Some(("mode".into(), "easy".into(), false)));
        // a color: kept as #rrggbb, a word isn't one
        let tint = get("tint");
        assert_eq!(tint.default_value(), Value::from("#ff8800"));
        assert_eq!(tint.read(Some("#80FF0000")), (Value::from("#80ff0000"), None));
        assert!(tint.read(Some("red")).1.is_some());
        // a list: comma-separated in the config file; empty is an empty list, not the default
        let words = get("words");
        assert_eq!(words.default_value(), serde_json::json!(["a", "b"]));
        assert_eq!(words.read(Some(" x, y ,, z")), (serde_json::json!(["x", "y", "z"]), None));
        assert_eq!(words.read(Some("")), (serde_json::json!([]), None));
        assert_eq!(words.format(&serde_json::json!(["x", "y, z"])), "x, y  z");
        // a path or a text left empty is empty; a missing one is its default
        assert_eq!(get("repo").read(Some("")), (Value::from(""), None));
        assert_eq!(get("speed").read(Some("")), (Value::from(4), None));
        let _ = fs::remove_dir_all(&d);

        let bad = |settings: &str| {
            let json = format!(r#"{{ "id": "rich", "api": 1, "settings": [ {} ] }}"#, settings);
            let d = folder("rich-bad", &[("extension.json", &json)]);
            let r = Manifest::read(&d).err().unwrap_or_default().join(" | ");
            let _ = fs::remove_dir_all(&d);
            r
        };
        assert!(bad(r#"{ "key": "s", "type": "int", "style": "slider" }"#).contains("needs `min` and `max`"));
        assert!(bad(r#"{ "key": "s", "type": "text", "style": "slider" }"#).contains("can't be shown"));
        assert!(bad(r#"{ "key": "s", "type": "bool", "show_if": "nope" }"#).contains("doesn't have"));
        assert!(bad(r#"{ "key": "s", "type": "bool", "show_if": "!s" }"#).contains("on itself"));
        assert!(bad(r#"{ "key": "s", "type": "color", "default": "blue" }"#).contains("isn't a color"));
        assert!(bad(r#"{ "key": "s", "type": "bool", "group": "G" }"#).contains("entry of its own"));
        let d = folder("rich-files", &[("extension.json", r#"{ "id": "rich", "api": 1, "prefs": "Gone.qml", "icon": "../x.png" }"#)]);
        let r = Manifest::read(&d).err().unwrap_or_default().join(" | ");
        assert!(r.contains("prefs") && r.contains("icon"), "{}", r);
        let _ = fs::remove_dir_all(&d);
    }

    /// The examples and the template are what people copy and learn from: each one loads, and its
    /// own settings page (`prefs`) names only settings it declares.
    #[test]
    fn the_examples_and_the_template_load() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("extensions");
        let mut dirs: Vec<std::path::PathBuf> = fs::read_dir(root.join("examples"))
            .unwrap()
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.join(FILE_NAME).is_file())
            .collect();
        dirs.push(root.join("template"));
        assert!(dirs.len() >= 7, "{:?}", dirs);
        let field = regex::Regex::new(r#"SettingField\s*\{\s*key:\s*"([^"]+)""#).unwrap();
        for d in &dirs {
            let m = Manifest::read(d).unwrap_or_else(|p| panic!("{}: {}", d.display(), p.join("; ")));
            if m.prefs.is_empty() {
                continue;
            }
            // (its code, not its comments)
            let qml: String = fs::read_to_string(d.join(&m.prefs))
                .unwrap()
                .lines()
                .filter(|l| !l.trim_start().starts_with("//"))
                .collect::<Vec<_>>()
                .join("\n");
            for c in field.captures_iter(&qml) {
                assert!(
                    m.fields().any(|s| s.key == c[1]),
                    "{}: its settings page names `{}`, which its extension.json doesn't declare",
                    d.display(),
                    &c[1]
                );
            }
        }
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
        assert!(bad(r#"{ "id": "snake", "api": 1, "settings": [ { "key": "x", "type": "date" } ] }"#).contains("`type`"));
        assert!(bad("not json").contains("can't be read"));
        assert!(valid_id("my-ext2") && !valid_id("2ext") && !valid_id("a_b") && !valid_id(""));
    }
}
