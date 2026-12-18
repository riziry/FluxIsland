//! The launcher overlay: the query, its results, the selection, the index of installed apps it
//! searches (also used to name apps for notifications and media), and the index of the user's
//! files (`launcher::files`), built in the background.
//!
//! Owns all of it. Running a result is the caller's (it may open pages or close the island).

use crate::launcher::{
    build_in_background, default_roots, home_dir, tidy_roots, today, AppIndex, FileHit, FileIndex,
    LaunchAction, LaunchResult,
};
use crate::qt;
use crate::services::{AppEvent, EventSink};
use crate::store::AppSettings;
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, Instant};

/// The first file index is built this long after start (out of the way of the first moments).
const FILES_FIRST_BUILD: Duration = Duration::from_secs(20);
/// Opening the launcher with an index older than this builds a fresh one (the old one answers
/// meanwhile).
const FILES_STALE: Duration = Duration::from_secs(10 * 60);
/// Files shown under the apps in a normal search, and in a `/` (files only) search.
const MIXED_FILE_HITS: usize = 5;
const FILE_MODE_HITS: usize = 20;
/// An app match at least this good (its name holds the query) comes before files; weaker ones,
/// letters scattered through the name, come after them.
const STRONG_APP: f64 = 50.0;

const FOLDER_GLYPH: &str = "\u{E8B7}";

/// Frequent apps on the empty launcher (one row).
const FREQUENT_N: usize = 6;
/// Row heights and the heading above a group (LauncherOverlay.qml draws them at these sizes).
const ROW: f64 = 46.0;
const ROW_CALC: f64 = 54.0;
const HEADING: f64 = 24.0;
/// The tallest the launcher gets.
const MAX_H: f64 = 452.0;

/// A result's group: its place in the list (rank) and the heading above it ("" = a top hit: what
/// was asked for outright, which needs no heading).
fn section_of(r: &LaunchResult) -> (usize, &'static str) {
    match r.kind {
        "calc" | "url" => (0, ""),
        "cmd" if r.key.starts_with("command:") && r.score < 900.0 => (1, "Commands"),
        "cmd" => (0, ""),
        "action" if r.key.starts_with("explorer:") => (7, "Search"),
        "action" if r.score >= 850.0 => (0, ""),
        "action" if r.key.starts_with("schedule:") || r.key.starts_with("todo:") => (3, "Schedule"),
        "action" => (4, env!("FLUX_APP_NAME")),
        "app" if r.score >= STRONG_APP => (2, "Apps"),
        "app" => (6, "More apps"),
        "file" => (5, "Files"),
        "web" => (7, "Search"),
        _ => (4, ""),
    }
}
const FILE_GLYPH: &str = "\u{E8A5}";

pub struct Launcher {
    query: String,
    /// the selected result; with no query, the selected frequent app
    sel: usize,
    results: Vec<LaunchResult>,
    /// per result: the heading it sits under ("" = a top hit, no heading)
    sections: Vec<&'static str>,
    /// the frequently used apps the empty launcher shows (arrows and Enter work on them)
    frequent: Vec<LaunchResult>,
    /// the empty launcher shows every app (otherwise it's compact: frequent apps and hints)
    browse_all: bool,
    /// With no query, nothing is selected until an arrow key or the pointer picks a frequent app,
    /// so Alt+Space and a stray Enter never start something.
    armed: bool,
    /// per result: its icon's key in the image store ("" = none, or an app's own)
    icons: Vec<String>,
    apps: AppIndex,
    files: Option<Arc<FileIndex>>,
    /// bumped when the file search settings change: a build for the old ones is dropped
    files_gen: u32,
    files_building: bool,
    files_built_at: Option<Instant>,
    files_due: Option<Instant>,
}

/// `image://flux/app/<n>` for an indexed app whose icon has loaded, "" otherwise.
fn icon_url(apps: &AppIndex, path: &str) -> String {
    if let Some(pos) = apps.apps.iter().position(|a| a.path == path) {
        let k = format!("app/{}", pos);
        if qt::has_image(&k) {
            return format!("image://flux/{}", k);
        }
    }
    String::new()
}

/// The image-store key of a found file's icon. Most icons depend on the type only, so they're
/// loaded once per extension; programs and shortcuts carry their own.
fn file_icon_key(h: &FileHit) -> String {
    if h.is_dir {
        return "fileicon/folder".to_string();
    }
    let ext = Path::new(&h.path)
        .extension()
        .map(|e| e.to_string_lossy().to_ascii_lowercase())
        .unwrap_or_default();
    if matches!(ext.as_str(), "exe" | "lnk" | "ico" | "url" | "appref-ms" | "msc" | "cpl" | "scr") {
        use std::hash::{Hash, Hasher};
        let mut hasher = std::collections::hash_map::DefaultHasher::new();
        h.path.to_lowercase().hash(&mut hasher);
        format!("fileicon/p/{:x}", hasher.finish())
    } else {
        format!("fileicon/x/{}", ext)
    }
}

/// Loads a found file's icon into the image store the first time its key is needed.
fn ensure_file_icon(key: &str, path: &str) {
    if !qt::has_image(key) {
        if let Some(img) = crate::gfx::file_icon(Path::new(path)) {
            qt::set_image(key.to_string(), Arc::new(img));
        }
    }
}

/// Explorer's own search for `q` in the user's folder (it also looks inside files).
fn explorer_search_url(q: &str) -> String {
    format!(
        "search-ms:query={}&crumb=location:{}",
        urlencoding::encode(q),
        urlencoding::encode(&home_dir().to_string_lossy())
    )
}

impl Launcher {
    pub fn new(now: Instant) -> Self {
        Self {
            query: String::new(),
            sel: 0,
            results: Vec::new(),
            sections: Vec::new(),
            frequent: Vec::new(),
            browse_all: false,
            armed: false,
            icons: Vec::new(),
            apps: AppIndex::new(),
            files: None,
            files_gen: 0,
            files_building: false,
            files_built_at: None,
            files_due: Some(now + FILES_FIRST_BUILD),
        }
    }

    pub fn apps(&self) -> &AppIndex {
        &self.apps
    }

    pub fn apps_mut(&mut self) -> &mut AppIndex {
        &mut self.apps
    }

    pub fn query(&self) -> &str {
        &self.query
    }

    pub fn has_query(&self) -> bool {
        !self.query.is_empty()
    }

    pub fn set_query(&mut self, q: String) {
        self.query = q;
        self.sel = 0;
        self.browse_all = false;
        self.armed = false;
    }

    pub fn clear_query(&mut self) {
        self.query.clear();
        self.sel = 0;
        self.browse_all = false;
        self.armed = false;
    }

    /// The empty launcher's "All apps": the whole list (true) or the compact view.
    pub fn set_browse_all(&mut self, on: bool) -> bool {
        if on == self.browse_all {
            return false;
        }
        self.browse_all = on;
        true
    }

    pub fn browse_all(&self) -> bool {
        self.browse_all
    }

    /// What the arrows move through: the results, or with no query the frequent apps.
    fn choices(&self) -> &[LaunchResult] {
        if self.query.trim().is_empty() {
            &self.frequent
        } else {
            &self.results
        }
    }

    /// Arrow keys: moves the selection, wrapping around. False with nothing to select.
    pub fn move_sel(&mut self, delta: isize) -> bool {
        let n = self.choices().len() as isize;
        if n == 0 {
            return false;
        }
        // the first arrow on the empty launcher picks the first (or last) frequent app
        if self.query.trim().is_empty() && !self.armed {
            self.armed = true;
            self.sel = if delta < 0 { (n - 1) as usize } else { 0 };
            return true;
        }
        self.sel = (((self.sel as isize + delta) % n + n) % n) as usize;
        true
    }

    /// The pointer moved over a result. False when it was already selected (or isn't there).
    pub fn set_sel(&mut self, idx: usize) -> bool {
        if idx < self.choices().len() && (idx != self.sel || !self.armed) {
            self.sel = idx;
            self.armed = true;
            return true;
        }
        false
    }

    /// The selected result, or None on the empty launcher before anything was picked.
    pub fn selected(&self) -> Option<usize> {
        (self.armed || !self.query.trim().is_empty()).then_some(self.sel)
    }

    /// A result (or with no query, a frequent app) to run.
    pub fn result(&self, idx: usize) -> Option<LaunchResult> {
        self.choices().get(idx).cloned()
    }

    // --- the file index ---

    /// The launcher opened: if its file index is old (or there is none yet), build one now.
    pub fn files_wanted(&mut self, now: Instant) {
        let stale = self
            .files_built_at
            .map_or(true, |t| now.saturating_duration_since(t) >= FILES_STALE);
        if stale && !self.files_building && self.files_due.map_or(true, |d| d > now) {
            self.files_due = Some(now);
        }
    }

    /// The file search settings changed: the index is built again (an old build is dropped).
    pub fn reset_files(&mut self, now: Instant) {
        self.files_gen = self.files_gen.wrapping_add(1);
        self.files = None;
        self.files_building = false;
        self.files_built_at = None;
        self.files_due = Some(now);
    }

    /// On the tick: starts a build on a background thread when one is due. With file search off,
    /// there's no index at all (no memory, no disk reads).
    pub fn poll_files(&mut self, now: Instant, s: &AppSettings, sink: &EventSink) {
        if !s.file_search {
            self.files = None;
            return;
        }
        match self.files_due {
            Some(due) if now >= due && !self.files_building => {}
            _ => return,
        }
        self.files_due = None;
        self.files_building = true;
        let folders = s.file_search_folders.clone();
        let gen = self.files_gen;
        let sink = sink.clone();
        std::thread::spawn(move || {
            let roots = if folders.is_empty() {
                default_roots()
            } else {
                tidy_roots(folders.iter().map(PathBuf::from).collect())
            };
            let index = build_in_background(&roots);
            sink.send(AppEvent::FilesIndexed { gen, index: Arc::new(index) });
        });
    }

    /// A build finished. False when it was for settings that have changed since (dropped).
    pub fn on_files_indexed(&mut self, gen: u32, index: Arc<FileIndex>, now: Instant) -> bool {
        if gen != self.files_gen {
            return false;
        }
        crate::app_info::log_trace(&format!("file index: {:?} (truncated: {})", index, index.truncated));
        self.files = Some(index);
        self.files_building = false;
        self.files_built_at = Some(now);
        true
    }

    /// How many names the file index holds (None before the first build), and whether a build
    /// is running (Settings shows both).
    pub fn files_status(&self) -> (Option<usize>, bool) {
        (self.files.as_ref().map(|f| f.len()), self.files_building)
    }

    /// Files and folders for `q`, with their icon keys; in a `/` search, Explorer's own search too.
    fn file_results(&self, q: &str, max: usize, s: &AppSettings, files_only: bool) -> Vec<(LaunchResult, String)> {
        let mut out = Vec::new();
        if let (true, Some(idx)) = (s.file_search, &self.files) {
            for h in idx.search(q, max, today(), &home_dir()) {
                let key = file_icon_key(&h);
                ensure_file_icon(&key, &h.path);
                out.push((
                    LaunchResult {
                        kind: "file",
                        title: h.name.clone(),
                        sub: h.folder.clone(),
                        glyph: if h.is_dir { FOLDER_GLYPH } else { FILE_GLYPH },
                        key: h.path.clone(),
                        icon: None,
                        copy_text: None,
                        action: LaunchAction::OpenFile(h.path),
                        score: 0.0,
                    },
                    key,
                ));
            }
        }
        if files_only && !q.is_empty() {
            out.push((
                LaunchResult {
                    kind: "action",
                    title: format!("Search \"{}\" in File Explorer", q),
                    sub: "Windows search · also looks inside files".to_string(),
                    glyph: "\u{E721}",
                    key: format!("explorer:{}", q),
                    icon: None,
                    copy_text: None,
                    action: LaunchAction::OpenUrl(explorer_search_url(q)),
                    score: 0.0,
                },
                String::new(),
            ));
        }
        out
    }

    /// Runs the search for the query (empty: no results, the frequent apps instead), and sorts
    /// the results into their groups (`section_of`): what was asked for outright first (a timer,
    /// a sum, a command), then commands, apps, the schedule, the island's own pages, files, loose
    /// app guesses and the web, each in score order. `/name` searches files only.
    pub fn refresh(&mut self, s: &AppSettings) {
        let q = self.query.trim().to_string();
        let found: Vec<(LaunchResult, String)> = if q.is_empty() {
            Vec::new()
        } else if let Some(fq) = q.strip_prefix('/') {
            self.file_results(fq.trim(), FILE_MODE_HITS, s, true)
        } else {
            let mut res: Vec<(LaunchResult, String)> =
                self.apps.search(&q, s).into_iter().map(|r| (r, String::new())).collect();
            // "?web", ">command" and ":command" are searches of their own
            if !q.starts_with(['?', '>', ':']) {
                res.extend(self.file_results(&q, MIXED_FILE_HITS, s, false));
            }
            res
        };
        let mut grouped: Vec<(usize, &'static str, LaunchResult, String)> = found
            .into_iter()
            .map(|(r, icon)| {
                let (rank, section) = section_of(&r);
                (rank, section, r, icon)
            })
            .collect();
        // stable: each group keeps its own (score) order
        grouped.sort_by_key(|g| g.0);
        self.sections = grouped.iter().map(|g| g.1).collect();
        let (results, icons): (Vec<LaunchResult>, Vec<String>) = grouped.into_iter().map(|g| (g.2, g.3)).unzip();
        self.results = results;
        self.icons = icons;
        self.frequent = if q.is_empty() { self.apps.frequent(s, FREQUENT_N) } else { Vec::new() };
        if self.sel >= self.choices().len() {
            self.sel = 0;
        }
    }

    /// Which results get a heading above them: where the group changes, and only when there's
    /// more than one group (a list of nothing but apps needs no "Apps").
    fn headings(&self) -> Vec<bool> {
        let named: std::collections::HashSet<&str> = self.sections.iter().copied().filter(|s| !s.is_empty()).collect();
        let several = named.len() > 1 || (named.len() == 1 && self.sections.iter().any(|s| s.is_empty()));
        self.sections
            .iter()
            .enumerate()
            .map(|(i, s)| several && !s.is_empty() && (i == 0 || self.sections[i - 1] != *s))
            .collect()
    }

    /// How tall the overlay is (keep in step with LauncherOverlay.qml's sizes): the compact
    /// start (frequent apps and hints), every app, or the results with their headings. A footer of
    /// key hints sits under all three.
    pub fn overlay_height(&self) -> f64 {
        // margins 14 + 10, the search bar 46 + 10, the footer 8 + 22
        const CHROME: f64 = 14.0 + 46.0 + 10.0 + 8.0 + 22.0 + 10.0;
        if self.query.trim().is_empty() {
            if self.browse_all {
                return MAX_H;
            }
            // the hint chips 28 + 12, the frequent row (a heading 20 + tiles 84 + 10), "All apps" 26
            let freq = if self.frequent.is_empty() { 0.0 } else { 20.0 + 84.0 + 10.0 };
            return CHROME + 28.0 + 12.0 + freq + 26.0;
        }
        let rows_h: f64 = self.results.iter().map(|r| if r.kind == "calc" { ROW_CALC } else { ROW }).sum();
        let heads = self.headings().iter().filter(|h| **h).count() as f64 * HEADING;
        (CHROME + rows_h + heads).clamp(CHROME + ROW, MAX_H)
    }

    /// The word on a result's key hint: what Enter does.
    fn action_label(r: &LaunchResult) -> &'static str {
        match (&r.action, r.kind) {
            (_, "calc") => "Copy",
            (_, "web") => "Search",
            (LaunchAction::StartTimerSecs(_), _) | (LaunchAction::StartTimerNamed(..), _) => "Start",
            (LaunchAction::AddEvent(_), _) | (LaunchAction::AddTodo(_), _) => "Add",
            (LaunchAction::RunCmd(_), _) | (LaunchAction::RunCommand(_), _) => "Run",
            (LaunchAction::OpenUrl(u), "action") if u.starts_with("search-ms:") => "Search",
            _ => "Open",
        }
    }

    /// The Launcher slice (run `refresh` first).
    pub fn slice(&self, s: &AppSettings) -> Value {
        let empty = self.query.trim().is_empty();
        let heads = self.headings();
        let results_json: Vec<Value> = self
            .results
            .iter()
            .enumerate()
            .map(|(idx, r)| {
                let icon = match r.kind {
                    "app" => icon_url(&self.apps, &r.key),
                    _ => match self.icons.get(idx) {
                        Some(k) if !k.is_empty() && qt::has_image(k) => format!("image://flux/{}", k),
                        _ => String::new(),
                    },
                };
                json!({
                    "idx": idx,
                    // stable per result (kind + what it opens), so rows can animate in place
                    "key": format!("{}:{}", r.kind, r.key),
                    "kind": r.kind,
                    "title": r.title,
                    "sub": r.sub,
                    "glyph": r.glyph,
                    "iconUrl": icon,
                    "actionLabel": Self::action_label(r),
                    "section": self.sections.get(idx).copied().unwrap_or(""),
                    "heading": heads.get(idx).copied().unwrap_or(false),
                })
            })
            .collect();

        let freq_json: Vec<Value> = self
            .frequent
            .iter()
            .map(|r| json!({ "name": r.title, "iconUrl": icon_url(&self.apps, &r.key), "path": r.key }))
            .collect();

        let browse_json: Vec<Value> = if empty && self.browse_all {
            self.apps
                .apps
                .iter()
                .enumerate()
                .take(96)
                .map(|(idx, a)| {
                    let k = format!("app/{}", idx);
                    let icon = if qt::has_image(&k) { format!("image://flux/{}", k) } else { String::new() };
                    json!({ "name": a.name, "path": a.path, "iconUrl": icon })
                })
                .collect()
        } else {
            Vec::new()
        };

        json!({
            "query": self.query,
            // -1: nothing picked yet (the empty launcher)
            "selected": self.selected().map_or(-1, |i| i as i64),
            "results": results_json,
            "frequent": freq_json,
            "allApps": browse_json,
            "totalApps": self.apps.apps.len(),
            "browseAll": self.browse_all,
            // the file index is being built (the footer says so: files may be missing for now)
            "indexing": self.files_building && s.file_search,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn launcher_with_files(dir: &Path) -> Launcher {
        let mut l = Launcher::new(Instant::now());
        let idx = FileIndex::build(&[dir.to_path_buf()]);
        assert!(l.on_files_indexed(0, Arc::new(idx), Instant::now()));
        l
    }

    fn tree() -> PathBuf {
        // one folder per call: tests run in parallel, and each removes its own when done
        static N: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
        let n = N.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        let root = std::env::temp_dir().join(format!("di-launcher-{}-{}", std::process::id(), n));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("Reports")).unwrap();
        std::fs::write(root.join(r"Reports\Quarterly budget.xlsx"), b"x").unwrap();
        root
    }

    #[test]
    fn files_come_after_apps_and_before_the_web() {
        let root = tree();
        let mut l = launcher_with_files(&root);
        let s = AppSettings::default();
        l.set_query("budget".into());
        l.refresh(&s);
        let kinds: Vec<&str> = l.results.iter().map(|r| r.kind).collect();
        let file = kinds.iter().position(|k| *k == "file").expect("a file result");
        let web = kinds.iter().position(|k| *k == "web").expect("the web search");
        assert!(file < web, "{kinds:?}");
        assert_eq!(l.results[file].title, "Quarterly budget.xlsx");
        // the folder, shown inside the user's folder as Windows shows it there
        let reports = root.join("Reports");
        assert_eq!(l.results[file].sub, crate::launcher::display_folder(&reports.to_string_lossy(), &home_dir()));
        assert!(matches!(&l.results[file].action, LaunchAction::OpenFile(p) if p.ends_with("Quarterly budget.xlsx")));
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn files_come_before_loose_app_guesses() {
        let root = tree();
        let mut l = launcher_with_files(&root);
        for name in ["Budget Planner", "Bulk Data Grabber Extended Tool"] {
            let lower = name.to_lowercase();
            l.apps_mut().apps.push(crate::launcher::AppEntry {
                name: name.into(),
                path: name.into(),
                initials: lower.split(' ').filter_map(|w| w.chars().next()).collect(),
                lower,
                icon: None,
            });
        }
        l.set_query("budget".into());
        l.refresh(&AppSettings::default());
        let titles: Vec<&str> = l.results.iter().map(|r| r.title.as_str()).collect();
        let pos = |t: &str| titles.iter().position(|x| *x == t).unwrap_or_else(|| panic!("{t} in {titles:?}"));
        assert!(pos("Budget Planner") < pos("Quarterly budget.xlsx"), "{titles:?}");
        assert!(pos("Quarterly budget.xlsx") < pos("Bulk Data Grabber Extended Tool"), "{titles:?}");
        let _ = std::fs::remove_dir_all(&root);
    }

    fn app(l: &mut Launcher, name: &str) {
        let lower = name.to_lowercase();
        l.apps_mut().apps.push(crate::launcher::AppEntry {
            name: name.into(),
            path: name.into(),
            initials: lower.split(' ').filter_map(|w| w.chars().next()).collect(),
            lower,
            icon: None,
        });
    }

    #[test]
    fn results_come_in_groups_with_headings() {
        let root = tree();
        let mut l = launcher_with_files(&root);
        app(&mut l, "Budget Planner");
        app(&mut l, "Bulk Data Grabber Extended Tool");
        let s = AppSettings::default();
        l.set_query("budget".into());
        l.refresh(&s);
        let groups: Vec<&str> = l.sections.clone();
        // apps, then files, then loose guesses, then the web; each group together
        let order: Vec<&str> = groups.iter().fold(Vec::new(), |mut v, g| {
            if v.last() != Some(g) {
                v.push(*g);
            }
            v
        });
        assert_eq!(order, ["Apps", "Files", "More apps", "Search"], "{groups:?}");
        let heads = l.headings();
        assert_eq!(heads.iter().filter(|h| **h).count(), 4);
        let v = l.slice(&s);
        assert_eq!(v["results"][0]["heading"], true);
        assert_eq!(v["results"][0]["section"], "Apps");
        assert_eq!(v["results"].as_array().unwrap().last().unwrap()["actionLabel"], "Search");
        // the height counts the headings: four of them, on top of the rows
        let rows = l.results.len() as f64 * ROW;
        let chrome = 14.0 + 46.0 + 10.0 + 8.0 + 22.0 + 10.0;
        assert_eq!(l.overlay_height(), (chrome + rows + 4.0 * HEADING).min(MAX_H));

        // a sum: the top hit, no heading; it reads "Copy"
        l.set_query("12*7".into());
        l.refresh(&s);
        assert_eq!(l.sections[0], "");
        assert_eq!(l.slice(&s)["results"][0]["actionLabel"], "Copy");
        // nothing but web results: no heading at all
        l.set_query("?flux".into());
        l.refresh(&s);
        assert!(l.headings().iter().all(|h| !h));
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn the_empty_launcher_selects_frequent_apps() {
        let mut l = Launcher::new(Instant::now());
        app(&mut l, "Firefox");
        app(&mut l, "Spotify");
        app(&mut l, "Paint");
        let mut s = AppSettings::default();
        s.launch_counts.insert("Spotify".into(), 9);
        s.launch_counts.insert("Firefox".into(), 4);
        l.refresh(&s);
        assert_eq!(l.frequent.iter().map(|r| r.title.as_str()).collect::<Vec<_>>(), ["Spotify", "Firefox"]);
        // nothing picked until an arrow: Enter does nothing
        assert_eq!(l.selected(), None);
        assert_eq!(l.slice(&s)["selected"], -1);
        assert!(l.move_sel(1));
        assert_eq!(l.selected(), Some(0));
        assert!(l.move_sel(1));
        assert_eq!(l.result(l.selected().unwrap()).map(|r| r.title), Some("Firefox".to_string()));
        assert!(l.move_sel(1), "wraps");
        assert_eq!(l.selected(), Some(0));
        // compact, until "All apps"; typing goes back to results
        let compact = l.overlay_height();
        assert!(compact < MAX_H);
        assert!(l.set_browse_all(true));
        assert_eq!(l.overlay_height(), MAX_H);
        assert_eq!(l.slice(&s)["allApps"].as_array().unwrap().len(), 3);
        l.set_query("spo".into());
        assert!(!l.browse_all());
        // no frequent apps yet (a new install): a shorter start
        let fresh = Launcher::new(Instant::now());
        assert!(fresh.overlay_height() < compact);
    }

    #[test]
    fn slash_searches_files_only_and_web_searches_stay_web() {
        let root = tree();
        let mut l = launcher_with_files(&root);
        let s = AppSettings::default();
        l.set_query("/report".into());
        l.refresh(&s);
        let kinds: Vec<&str> = l.results.iter().map(|r| r.kind).collect();
        assert_eq!(kinds, ["file", "action"]); // the folder, then Explorer's search
        assert!(l.results[1].title.contains("File Explorer"));
        l.set_query("?budget".into());
        l.refresh(&s);
        assert!(l.results.iter().all(|r| r.kind == "web"));
        // file search off: no files
        let mut off = AppSettings::default();
        off.file_search = false;
        l.set_query("budget".into());
        l.refresh(&off);
        assert!(l.results.iter().all(|r| r.kind != "file"));
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn an_index_built_for_old_settings_is_dropped() {
        let mut l = Launcher::new(Instant::now());
        l.reset_files(Instant::now());
        let idx = Arc::new(FileIndex::build(&[]));
        assert!(!l.on_files_indexed(0, idx.clone(), Instant::now()));
        assert!(l.on_files_indexed(1, idx, Instant::now()));
    }
}
