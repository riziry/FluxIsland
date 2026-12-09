//! The island's pages: which there are (the built-in ones, then the extensions'), their order and
//! visibility (settings), the pages the island has right now, and Home's shortcut tiles.

use crate::store::AppSettings;

/// The built-in pages, in their first-start order.
pub const ALL_PAGES: &[&str] = &[
    "home", "media", "calendar", "notifications", "ai", "timer", "todo", "shelf", "system", "games",
];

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
