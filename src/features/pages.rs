//! The island's pages: which there are (the built-in ones, then the extensions'), their order and
//! visibility (settings), the pages the island has right now, and Home's shortcut tiles.

use crate::store::AppSettings;

/// The built-in pages, in their first-start order.
pub const ALL_PAGES: &[&str] = &[
    "home", "media", "calendar", "notifications", "ai", "timer", "todo", "shelf", "system", "games",
];

/// When a page is built.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Build {
    /// as the island starts, and kept ready
    Start,
    /// when the open island is on it or next to it (ready before you swipe to it)
    Near,
    /// only when it's the page on screen
    Visit,
}

impl Build {
    pub fn parse(s: &str) -> Option<Build> {
        match s.trim().to_ascii_lowercase().as_str() {
            "start" => Some(Build::Start),
            "near" => Some(Build::Near),
            "visit" => Some(Build::Visit),
            _ => None,
        }
    }
    pub fn name(self) -> &'static str {
        match self {
            Build::Start => "start",
            Build::Near => "near",
            Build::Visit => "visit",
        }
    }
}

/// How a page is loaded and kept: its own defaults (built-in, or its extension's manifest), with
/// the user's `pages` settings over them (`effective_load`). docs/extensions/performance.md
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageLoad {
    pub build: Build,
    /// let go this many seconds after it was last on screen, and built again on the next visit
    /// (0: kept once built)
    pub release: u32,
    /// compiled ahead in the background preload (`pages:preload`), so a first visit only builds it
    pub preload: bool,
    /// built across frames when it isn't the page being opened (false: in one go)
    pub async_build: bool,
}

impl Default for PageLoad {
    /// The island's usual: built when near, kept, compiled ahead, across frames.
    fn default() -> Self {
        Self { build: Build::Near, release: 0, preload: true, async_build: true }
    }
}

impl PageLoad {
    pub fn to_json(self) -> serde_json::Value {
        serde_json::json!({
            "build": self.build.name(),
            "release": self.release,
            "preload": self.preload,
            "async": self.async_build,
        })
    }
}

/// One `page:value` item of the `pages:build` / `release` / `precompile` lists.
fn split_item(item: &str) -> Option<(&str, &str)> {
    let (k, v) = item.split_once(':').or_else(|| item.split_once('='))?;
    let (k, v) = (k.trim(), v.trim());
    (!k.is_empty() && !v.is_empty()).then_some((k, v))
}

/// A release time: seconds (`120`, `120s`), minutes (`2m`), or `keep` / `0`.
pub fn parse_seconds(v: &str) -> Option<u32> {
    let v = v.trim().to_ascii_lowercase();
    if v == "keep" || v == "never" {
        return Some(0);
    }
    let secs = if let Some(m) = v.strip_suffix('m') {
        m.trim().parse::<f64>().ok()? * 60.0
    } else {
        v.trim_end_matches('s').trim().parse::<f64>().ok()?
    };
    (secs.is_finite() && secs >= 0.0).then(|| secs.round().min(86_400.0) as u32)
}

fn on_off(v: &str) -> Option<bool> {
    match v.to_ascii_lowercase().as_str() {
        "on" | "true" | "yes" | "1" => Some(true),
        "off" | "false" | "no" | "0" => Some(false),
        _ => None,
    }
}

/// The value the user gave `page` in one of the lists, read by `read`.
fn item_for<T>(list: &[String], page: &str, read: impl Fn(&str) -> Option<T>) -> Option<T> {
    list.iter().filter_map(|i| split_item(i)).filter(|(k, _)| *k == page).find_map(|(_, v)| read(v))
}

/// The list items the config file gets wrong (an unknown mode, a bad time), for its note.
pub fn load_problems(s: &AppSettings) -> Vec<String> {
    let mut out = Vec::new();
    let mut check = |key: &str, list: &[String], ok: &dyn Fn(&str) -> bool, want: &str| {
        for i in list {
            match split_item(i) {
                Some((_, v)) if ok(v) => {}
                _ => out.push(format!("pages:{} `{}`: write page:{}", key, i.trim(), want)),
            }
        }
    };
    check("build", &s.page_build, &|v| Build::parse(v).is_some(), "start|near|visit");
    check("release", &s.page_release, &|v| parse_seconds(v).is_some(), "seconds (or 2m, keep)");
    check("precompile", &s.page_precompile, &|v| on_off(v).is_some(), "on|off");
    out
}

/// A page's loading with the user's settings over its own defaults: `pages:build`,
/// `pages:release`, `pages:precompile` (each a list of `page:value`). Home is always built at
/// start and kept.
pub fn effective_load(info: &PageInfo, s: &AppSettings) -> PageLoad {
    with_user_load(&info.key, info.load, s)
}

/// `load` (a page's own defaults) with the user's settings for page `k` over it.
pub fn with_user_load(k: &str, mut l: PageLoad, s: &AppSettings) -> PageLoad {
    if let Some(b) = item_for(&s.page_build, k, Build::parse) {
        l.build = b;
    }
    if let Some(secs) = item_for(&s.page_release, k, parse_seconds) {
        l.release = secs;
    }
    if let Some(p) = item_for(&s.page_precompile, k, on_off) {
        l.preload = p;
    }
    if k == "home" {
        l.build = Build::Start;
        l.release = 0;
    }
    l
}

/// Sets the user's override of a page's loading (Settings → Advanced → Page loading). A value
/// that equals the page's own default drops the override, so the lists hold only real changes.
pub fn set_load_override(info: &PageInfo, s: &mut AppSettings, build: Option<Build>, release: Option<u32>, preload: Option<bool>) {
    let k = info.key.clone();
    let mine = |i: &String| split_item(i).map_or(false, |(p, _)| p == k);
    if let Some(b) = build {
        s.page_build.retain(|i| !mine(i));
        if b != info.load.build {
            s.page_build.push(format!("{}:{}", k, b.name()));
        }
    }
    if let Some(r) = release {
        s.page_release.retain(|i| !mine(i));
        if r != info.load.release {
            s.page_release.push(format!("{}:{}", k, if r == 0 { "keep".to_string() } else { r.to_string() }));
        }
    }
    if let Some(p) = preload {
        s.page_precompile.retain(|i| !mine(i));
        if p != info.load.preload {
            s.page_precompile.push(format!("{}:{}", k, if p { "on" } else { "off" }));
        }
    }
}

/// One page the island can show: a built-in one or an extension's.
#[derive(Clone, Debug, PartialEq)]
pub struct PageInfo {
    pub key: String,
    /// the dock's name for it
    pub label: String,
    /// a FluentIcon name or codepoint
    pub glyph: String,
    /// its height in the open island, logical px, the dock not counted
    pub height: f64,
    /// the open island is at least this wide on it (0: the usual width)
    pub min_width: f64,
    /// it takes the keyboard as it opens (typing, a game)
    pub keyboard: bool,
    /// the extension it comes from ("" for a built-in page)
    pub extension: String,
    /// how it's loaded and kept, by default (`effective_load` lays the user's settings over it)
    pub load: PageLoad,
}

/// The built-in pages: (key, label, glyph, height, min width, keyboard).
const BUILT_IN: &[(&str, &str, &str, f64, f64, bool)] = &[
    ("home", "Home", "\u{E80F}", 222.0, 0.0, false),
    ("media", "Media", "\u{E8D6}", 212.0, 0.0, false),
    ("calendar", "Calendar", "\u{E787}", 286.0, 0.0, true),
    ("notifications", "Notifications", "\u{EA8F}", 262.0, 0.0, false),
    ("ai", "AI", "\u{E8BD}", 382.0, 0.0, true),
    ("timer", "Timer", "\u{E916}", 228.0, 0.0, false),
    ("todo", "To-do", "\u{E9D5}", 270.0, 0.0, true),
    ("shelf", "Shelf", "\u{E8B7}", 218.0, 0.0, false),
    ("system", "System", "\u{E9D9}", 252.0, 0.0, false),
    ("games", "Games", "\u{E7FC}", 216.0, 444.0, true),
];

/// Every page the island knows: the built-in ones, then those of the extensions that are loaded.
#[derive(Clone, Debug)]
pub struct PageRegistry {
    pages: Vec<PageInfo>,
}

impl Default for PageRegistry {
    fn default() -> Self {
        Self::built_in()
    }
}

impl PageRegistry {
    pub fn built_in() -> Self {
        let pages = BUILT_IN
            .iter()
            .map(|&(key, label, glyph, height, min_width, keyboard)| PageInfo {
                key: key.to_string(),
                label: label.to_string(),
                glyph: glyph.to_string(),
                height,
                min_width,
                keyboard,
                extension: String::new(),
                // Home is on screen first, every time: built at start (the others when near)
                load: if key == "home" { PageLoad { build: Build::Start, ..PageLoad::default() } } else { PageLoad::default() },
            })
            .collect();
        Self { pages }
    }

    /// The built-in pages and these extension pages after them (one whose key a page already has
    /// is left out: a built-in page always wins).
    pub fn with_extensions(ext: Vec<PageInfo>) -> Self {
        let mut reg = Self::built_in();
        for p in ext {
            if !reg.knows(&p.key) {
                reg.pages.push(p);
            }
        }
        reg
    }

    pub fn get(&self, key: &str) -> Option<&PageInfo> {
        self.pages.iter().find(|p| p.key == key)
    }

    pub fn knows(&self, key: &str) -> bool {
        self.get(key).is_some()
    }

    pub fn all(&self) -> &[PageInfo] {
        &self.pages
    }

    /// Whether `key` is one of the built-in pages (an extension can't take it).
    pub fn is_built_in(key: &str) -> bool {
        ALL_PAGES.contains(&key)
    }
}

/// Home's shortcut tiles: (id, glyph, label).
pub const HOME_SHORTCUT_CATALOG: &[(&str, &str, &str)] = &[
    ("search", "search", "Search"),
    ("caffeine", "caffeine", "Caffeine"),
    ("walls", "walls", "Wallpapers"),
    ("timer", "timer", "Timer"),
    ("settings", "settings", "Settings"),
    ("ai", "ai", "AI"),
    ("todo", "todo", "To-do"),
    ("calendar", "calendar", "Calendar"),
    ("notifications", "bell", "Alerts"),
    ("shelf", "shelf", "Shelf"),
    ("system", "system", "System"),
    ("games", "games", "Games"),
    ("media", "media", "Media"),
];

/// A page's label and glyph (the dock and the Settings list).
pub fn label_glyph(reg: &PageRegistry, page: &str) -> (String, String) {
    match reg.get(page) {
        Some(p) => (p.label.clone(), p.glyph.clone()),
        None => ("Home".to_string(), "\u{E80F}".to_string()),
    }
}

/// What the island has right now, beyond the settings.
pub struct PageContext<'a> {
    /// a player is open (the Media page shows only then)
    pub media_session: bool,
    /// a hidden page opened for the moment (a toast or hotkey asked for it)
    pub transient: Option<&'a str>,
}

/// The pages in the user's order (unknown names dropped, missing ones appended). Without
/// `include_hidden`: only those the island shows now (hidden ones, Media without a player and a
/// popped-out To-do left out; Home and a transient page always in).
pub fn ordered(reg: &PageRegistry, s: &AppSettings, ctx: &PageContext, include_hidden: bool) -> Vec<String> {
    let mut res: Vec<String> = Vec::new();
    for k in &s.page_order {
        if reg.knows(k) && !res.contains(k) {
            res.push(k.clone());
        }
    }
    for p in reg.all() {
        if !res.iter().any(|r| r == &p.key) {
            res.push(p.key.clone());
        }
    }
    if !include_hidden {
        res.retain(|k| {
            if k == "home" {
                return true;
            }
            // popped out into its own window: the island gets it back when that closes
            if k == "todo" && s.todo_float {
                return false;
            }
            if k == "ai" && s.ai_float {
                return false;
            }
            if ctx.transient == Some(k.as_str()) {
                return true;
            }
            if k == "media" && !ctx.media_session {
                return false;
            }
            !s.hidden_pages.contains(k)
        });
    }
    res
}

/// Home's tiles (at most 5, in the user's order; the default five when none are picked). A tile is
/// one of the catalog's, one of the user's commands (config file), or a loaded extension's
/// (`ext_tiles`: their keys).
pub fn home_shortcuts(s: &AppSettings, ext_tiles: &[String]) -> Vec<String> {
    if s.home_tiles.is_empty() {
        return ["search", "caffeine", "walls", "timer", "settings"].into_iter().map(String::from).collect();
    }
    let mut out: Vec<String> = Vec::new();
    for id in &s.home_tiles {
        let known = HOME_SHORTCUT_CATALOG.iter().any(|(k, _, _)| k == id)
            || s.commands.contains_key(id)
            || ext_tiles.contains(id);
        if known && !out.contains(id) {
            out.push(id.clone());
            if out.len() >= 5 {
                break;
            }
        }
    }
    if out.is_empty() {
        out.push("search".to_string());
    }
    out
}

/// A command's tile and launcher label: `update-all` → "Update all".
pub fn command_label(name: &str) -> String {
    let spaced = name.replace(['-', '_'], " ");
    let mut cs = spaced.chars();
    match cs.next() {
        Some(c) => c.to_uppercase().chain(cs).collect(),
        None => String::new(),
    }
}

/// A command's tile glyph (a FluentIcon name), from what it runs.
pub fn command_glyph(line: &str) -> &'static str {
    use crate::launcher::{parse_command_line, CommandLine};
    match parse_command_line(line) {
        CommandLine::Terminal(_) => "terminal",
        CommandLine::Open(t) if t.to_ascii_lowercase().starts_with("ms-settings:") => "settings",
        CommandLine::Open(t) if t.contains("://") || t.to_ascii_lowercase().starts_with("mailto:") => "globe",
        CommandLine::Open(t) if std::path::Path::new(&t).is_dir() => "folder",
        CommandLine::Open(_) => "file",
        CommandLine::Program { .. } => "app",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn order_keeps_the_users_order_and_hides_what_isnt_there() {
        let mut s = AppSettings::default();
        s.page_order = vec!["timer".into(), "bogus".into(), "home".into(), "timer".into()];
        s.hidden_pages = vec!["games".into()];
        s.todo_float = true;
        s.ai_float = true;
        let ctx = PageContext { media_session: false, transient: None };
        let reg = PageRegistry::built_in();
        let all = ordered(&reg, &s, &ctx, true);
        assert_eq!(&all[..3], &["timer", "home", "media"]);
        assert_eq!(all.len(), ALL_PAGES.len());
        let shown = ordered(&reg, &s, &ctx, false);
        assert!(!shown.iter().any(|p| p == "media" || p == "games" || p == "todo" || p == "ai"));
        // a hidden page asked for right now shows
        let ctx = PageContext { media_session: false, transient: Some("games") };
        assert!(ordered(&reg, &s, &ctx, false).iter().any(|p| p == "games"));
    }

    fn ext_page(key: &str) -> PageInfo {
        PageInfo {
            key: key.into(),
            label: key.into(),
            glyph: "games".into(),
            height: 240.0,
            min_width: 0.0,
            keyboard: false,
            extension: key.into(),
            load: PageLoad::default(),
        }
    }

    #[test]
    fn extension_pages_come_after_the_built_in_ones_and_can_be_ordered_and_hidden() {
        let reg = PageRegistry::with_extensions(vec![ext_page("snake"), ext_page("home"), ext_page("notes")]);
        // a built-in key can't be taken
        assert_eq!(reg.get("home").map(|p| p.extension.as_str()), Some(""));
        assert_eq!(reg.all().len(), ALL_PAGES.len() + 2);
        let mut s = AppSettings::default();
        s.page_order = vec!["snake".into(), "home".into(), "gone".into()];
        s.hidden_pages = vec!["notes".into()];
        let ctx = PageContext { media_session: true, transient: None };
        let all = ordered(&reg, &s, &ctx, true);
        assert_eq!(&all[..2], &["snake", "home"]);
        assert_eq!(all.last().map(|s| s.as_str()), Some("notes"));
        assert!(!all.iter().any(|p| p == "gone"));
        assert!(!ordered(&reg, &s, &ctx, false).iter().any(|p| p == "notes"));
        // an extension that's no longer loaded: its page just isn't there
        let built = PageRegistry::built_in();
        assert!(!ordered(&built, &s, &ctx, true).iter().any(|p| p == "snake"));
        assert_eq!(label_glyph(&reg, "snake"), ("snake".to_string(), "games".to_string()));
    }

    #[test]
    fn a_pages_loading_is_its_default_with_the_users_lists_over_it() {
        let reg = PageRegistry::with_extensions(vec![PageInfo {
            load: PageLoad { build: Build::Visit, release: 30, preload: false, async_build: true },
            ..ext_page("snake")
        }]);
        let mut s = AppSettings::default();
        let load = |reg: &PageRegistry, s: &AppSettings, k: &str| effective_load(reg.get(k).unwrap(), s);
        // the defaults: Home at start, the others near, kept, compiled ahead; an extension's own
        assert_eq!(load(&reg, &s, "home").build, Build::Start);
        assert_eq!(load(&reg, &s, "media"), PageLoad::default());
        assert_eq!(load(&reg, &s, "snake").build, Build::Visit);
        // the user's lists win, both ways
        s.page_build = vec!["media:visit".into(), "snake:near".into(), "home:visit".into()];
        s.page_release = vec!["games:2m".into(), "snake:keep".into(), "system:90s".into()];
        s.page_precompile = vec!["media:off".into(), "snake:on".into()];
        assert_eq!(load(&reg, &s, "media"), PageLoad { build: Build::Visit, release: 0, preload: false, async_build: true });
        assert_eq!(load(&reg, &s, "snake"), PageLoad { build: Build::Near, release: 0, preload: true, async_build: true });
        assert_eq!(load(&reg, &s, "games").release, 120);
        assert_eq!(load(&reg, &s, "system").release, 90);
        // Home stays at start, kept
        assert_eq!(load(&reg, &s, "home").build, Build::Start);
        assert!(load_problems(&s).is_empty());
        s.page_build.push("ai:sometimes".into());
        s.page_release.push("ai".into());
        assert_eq!(load_problems(&s).len(), 2);
    }

    #[test]
    fn settings_write_only_what_differs_from_a_pages_default() {
        let reg = PageRegistry::built_in();
        let media = reg.get("media").unwrap();
        let mut s = AppSettings::default();
        set_load_override(media, &mut s, Some(Build::Visit), Some(60), Some(false));
        assert_eq!((s.page_build.clone(), s.page_release.clone(), s.page_precompile.clone()),
                   (vec!["media:visit".to_string()], vec!["media:60".to_string()], vec!["media:off".to_string()]));
        assert_eq!(effective_load(media, &s), PageLoad { build: Build::Visit, release: 60, preload: false, async_build: true });
        // back to its defaults: the lists empty again
        set_load_override(media, &mut s, Some(Build::Near), Some(0), Some(true));
        assert!(s.page_build.is_empty() && s.page_release.is_empty() && s.page_precompile.is_empty());
        assert_eq!(parse_seconds("5m"), Some(300));
        assert_eq!(parse_seconds("keep"), Some(0));
        assert_eq!(parse_seconds("soon"), None);
    }

    #[test]
    fn commands_can_be_home_tiles() {
        let mut s = AppSettings::default();
        s.commands.insert("update-all".into(), ">winget upgrade --all".into());
        s.home_tiles = vec!["search".into(), "update-all".into(), "nope".into(), "update-all".into()];
        assert_eq!(home_shortcuts(&s, &[]), vec!["search".to_string(), "update-all".to_string()]);
        // an extension's tile counts while the extension runs
        assert_eq!(home_shortcuts(&s, &["nope".to_string()]).len(), 3);
        // the command went away (config edited): so does its tile
        s.commands.clear();
        assert_eq!(home_shortcuts(&s, &[]), vec!["search".to_string()]);
        assert_eq!(command_label("update-all"), "Update all");
        assert_eq!(command_glyph(">winget upgrade --all"), "terminal");
        assert_eq!(command_glyph("https://github.com"), "globe");
        assert_eq!(command_glyph("ms-settings:display"), "settings");
        assert_eq!(command_glyph("notepad.exe"), "app");
    }
}
