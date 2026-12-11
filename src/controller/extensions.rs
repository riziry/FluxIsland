//! Extensions glue: looking for them again (the config file changed, one was made or turned on),
//! the page registry and everything that shows them, the development folders' watcher, and
//! building an extension's QML again when its files change.

use super::*;
use crate::features::toasts::{ToastEvent, PRI_SYSTEM};
use serde_json::Value;

/// A long line for an extension's log, cut.
fn clip(s: &str) -> String {
    if s.chars().count() > 400 {
        format!("{}…", s.chars().take(400).collect::<String>())
    } else {
        s.to_string()
    }
}

impl AppController {
    /// Which extensions there are or run changed: look again (`rescan`), and refresh everything
    /// that shows them. The island leaves a page or a game that went away.
    pub(crate) fn extensions_changed(&mut self, rescan: bool) {
        if rescan {
            self.exts.rescan(&self.store.s);
        }
        self.pages = PageRegistry::with_extensions(self.exts.page_infos(&self.store.s));
        if !self.pages.knows(&self.shell.page) {
            self.shell.page = "home".to_string();
        }
        if let Some(g) = self.games.active_game.clone() {
            if g.starts_with("ext:") && self.exts.game(&self.store.s, &g).is_none() {
                self.games.close_game();
            }
        }
        self.watch_dev_folders();
        self.push_extensions();
        self.push_games();
        self.push_settings();
        self.push_island();
    }

    /// Watches the loaded extensions' development folders (none: the watcher stops).
    pub(crate) fn watch_dev_folders(&mut self) {
        let folders = self.exts.dev_folders(&self.store.s);
        if let Ok(mut w) = self.ext_watch.lock() {
            w.set(folders);
        }
        crate::extensions::watch::ensure_running(&self.ext_watch, &self.sink);
    }

    /// Files changed in these extensions' development folders: read their manifests again and
    /// build their QML again.
    pub(crate) fn extension_files_changed(&mut self, ids: &[String]) {
        self.exts.rescan(&self.store.s);
        for id in ids {
            self.exts.bump(id);
            // its helper starts over with the new files (and gets another chance if it kept stopping)
            self.stop_helper(id);
            self.helpers.forgive(id);
            crate::app_info::log_trace(&format!("extension {} reloaded", id));
            qt::ext_log(id, "log", "its files changed: reloaded");
        }
        self.extensions_changed(false);
    }

    /// Settings → Extensions, on this extension's page with its log (the error card's Log, an
    /// error's toast, `--ipc ext log <id>`).
    pub(crate) fn show_extension_log(&mut self, id: &str) {
        self.show_extension_page(id, "log");
    }

    /// Settings → Extensions, on this extension's page at `tab` ("settings", "details", "log"):
    /// `ext.openSettings()`, `--ipc ext settings <id>`.
    pub(crate) fn show_extension_page(&mut self, id: &str, tab: &str) {
        if self.exts.get(id).is_none() {
            return;
        }
        self.exts.show_page(id, tab);
        self.push_extensions();
        self.open_settings(Some("extensions"));
    }

    /// One of an extension's settings changed (its page in Settings, its own `ext.setSetting`):
    /// kept, written back to the config file, and told to its QML and its helper.
    pub(crate) fn set_extension_setting(&mut self, id: &str, key: &str, value: &Value) {
        if self.exts.set_setting(&mut self.store.s, id, key, value) {
            self.store.save_settings();
            self.push_extensions();
            self.tell_helper_settings(id);
        }
    }

    /// A folder or file setting: Windows' picker, over Settings; the path picked is the setting.
    pub(crate) fn pick_extension_path(&mut self, id: &str, key: &str) {
        let Some(decl) = self.exts.get(id).and_then(|e| e.manifest.fields().find(|d| d.key == key).cloned()) else { return };
        let folder = match decl.kind.as_str() {
            "folder" => true,
            "file" => false,
            _ => return,
        };
        let current = self
            .exts
            .get(id)
            .map(|e| self.exts.settings_of(e, &self.store.s).0)
            .and_then(|v| v.get(key).and_then(|x| x.as_str()).map(String::from))
            .unwrap_or_default();
        let owner = self.shell.shown_aux("settings").unwrap_or(self.shell.island_hwnd);
        let title = if decl.label.is_empty() { decl.key.clone() } else { decl.label.clone() };
        if let Some(path) = crate::dragdrop::pick_path_dialog(owner, &current, folder, &title, &decl.filter) {
            self.set_extension_setting(id, key, &Value::String(path));
        }
    }

    // ---- installing from GitHub (extensions::install), on a worker -------------------------------

    /// Installs and updates from GitHub are allowed (`extensions:github`); off, Settings says so.
    fn github_allowed(&mut self) -> bool {
        if self.store.s.ext_github {
            return true;
        }
        self.exts.done("Installs from GitHub are off (Settings → Extensions, or extensions:github)".into(), true);
        self.push_extensions();
        false
    }

    /// Installs (or updates) an extension from GitHub ("owner/repo[@branch][/folder]") on a
    /// worker; Settings shows it's busy meanwhile. One at a time.
    pub(crate) fn install_extension(&mut self, target: &str) {
        if self.exts.busy() || target.trim().is_empty() {
            return;
        }
        if !self.github_allowed() {
            return;
        }
        let root = self.exts.installed_root().to_path_buf();
        let target = target.trim().to_string();
        self.exts.set_busy(true, &format!("Getting {}…", target));
        self.push_extensions();
        let sink = self.sink.clone();
        let _ = std::thread::Builder::new().name("ext-install".into()).spawn(move || {
            let res = crate::extensions::install::install(&root, &target);
            sink.send(AppEvent::ExtensionInstalled(res));
        });
    }

    pub(crate) fn extension_installed(&mut self, res: Result<(String, String, bool), String>) {
        match res {
            Ok((id, version, updated)) => {
                self.exts.clear_update(&id);
                let v = if version.is_empty() { String::new() } else { format!(" {}", version) };
                let note = if updated {
                    format!("Updated {} to{}", id, v)
                } else {
                    format!("Installed {}{}. It's off: turn it on below", id, v)
                };
                // an update of one that runs: its new files are read, its helper starts over
                if updated && self.exts.is_loaded(&self.store.s, &id) {
                    self.exts.bump(&id);
                    self.stop_helper(&id);
                    self.helpers.forgive(&id);
                }
                self.exts.done(note.clone(), false);
                self.extensions_changed(true);
                let toast = ToastEvent::system("ext-install", PRI_SYSTEM, 5000)
                    .glyph("extension")
                    .accent(self.accent())
                    .title(if updated { "Extension updated" } else { "Extension installed" })
                    .subtitle(note)
                    .on_click(crate::features::toasts::ToastAction::OpenSettings("extensions"));
                self.post_toast(toast);
            }
            Err(e) => {
                crate::app_info::log_write(&format!("extension install: {}", e));
                self.exts.done(e, true);
                self.push_extensions();
            }
        }
    }

    /// Asks GitHub whether the extensions installed from it have newer versions (on a worker).
    pub(crate) fn check_extension_updates(&mut self) {
        if self.exts.busy() || !self.github_allowed() {
            return;
        }
        let sources = self.exts.sources();
        if sources.is_empty() {
            self.exts.done("Nothing here came from GitHub".into(), false);
            self.push_extensions();
            return;
        }
        self.exts.set_busy(true, "Looking for updates…");
        self.push_extensions();
        let sink = self.sink.clone();
        let _ = std::thread::Builder::new().name("ext-updates".into()).spawn(move || {
            let mut found = std::collections::HashMap::new();
            let mut errors = Vec::new();
            for (id, src) in sources {
                match crate::extensions::install::update_available(&src) {
                    Ok(Some(v)) => {
                        found.insert(id, v);
                    }
                    Ok(None) => {}
                    Err(e) => errors.push(format!("{}: {}", id, e)),
                }
            }
            sink.send(AppEvent::ExtensionUpdates { found, errors });
        });
    }

    pub(crate) fn extension_updates(&mut self, found: std::collections::HashMap<String, String>, errors: Vec<String>) {
        let n = found.len();
        self.exts.set_updates(found);
        let note = match (n, errors.is_empty()) {
            (0, true) => "All up to date".to_string(),
            (n, true) => format!("{} update{}", n, if n == 1 { "" } else { "s" }),
            (_, false) => errors.join("; "),
        };
        self.exts.done(note, !errors.is_empty() && n == 0);
        self.push_extensions();
    }

    /// Removes an installed extension: turned off, its helper and window closed, its folder
    /// deleted. Its data stays (extension-data\<id>.json), for if it comes back. One in a
    /// development folder isn't removed (that folder is yours).
    pub(crate) fn remove_extension(&mut self, id: &str) {
        let Some(e) = self.exts.found().iter().find(|e| e.id() == id && !e.dev).cloned() else { return };
        self.stop_helper(id);
        self.exts.set_loaded(&mut self.store.s, id, false);
        self.store.s.ext_floats.remove(id);
        self.store.s.plugin_settings.remove(id);
        self.store.save_settings();
        match crate::extensions::install::remove(&e.dir) {
            Ok(()) => self.exts.done(format!("Removed {} (what it kept stays, for if it comes back)", e.manifest.name), false),
            Err(err) => self.exts.done(err, true),
        }
        self.exts.clear_update(id);
        self.extensions_changed(true);
    }

    // ---- helper programs (extensions::helper) ---------------------------------------------------

    /// Its page, its floating window (out, not tucked) or one of its games is on screen.
    pub(crate) fn ext_on_screen(&self, id: &str) -> bool {
        let s = &self.store.s;
        self.shell.showing(id)
            || (self.exts.float_open(s, id) && !s.ext_floats.get(id).is_some_and(|f| f.tucked))
            || (self.shell.showing("games")
                && self.games.active_game.as_deref().is_some_and(|g| g.starts_with(&format!("ext:{}/", id))))
    }

    /// On the tick: a helper starts when it's wanted (`start: open`: its UI on screen; `always`:
    /// while the extension is on) and stops a minute after its UI was last seen. Nothing to do
    /// (and nothing done) without a loaded extension that has a helper.
    pub(crate) fn tick_helpers(&mut self, now: Instant) {
        // helper programs off (`extensions:helpers`): none runs
        if !self.store.s.ext_helpers {
            if self.helpers.any_running() {
                for id in self.helpers.running_ids() {
                    self.stop_helper(&id);
                }
            }
            return;
        }
        // (id, start always, seconds it stays after its UI was last seen)
        let wanted: Vec<(String, bool, f64)> = self
            .exts
            .loaded(&self.store.s)
            .filter_map(|e| e.manifest.helper.as_ref().map(|h| (e.id().to_string(), h.start == "always", h.stop_after)))
            .collect();
        if wanted.is_empty() && !self.helpers.any_running() {
            return;
        }
        // helpers of extensions that went away
        let gone: Vec<String> = self.helpers.running_ids().into_iter().filter(|id| !wanted.iter().any(|(w, _, _)| w == id)).collect();
        for id in gone {
            self.stop_helper(&id);
        }
        for (id, always, stop_after) in wanted {
            let on = self.ext_on_screen(&id);
            let seen = self.helper_seen.entry(id.clone()).or_insert((now, !on));
            if on {
                seen.0 = now;
            }
            // its manifest's `stop_after` (default 60 s)
            let recent = now.duration_since(seen.0) < std::time::Duration::from_secs_f64(stop_after);
            let want = always || on || (recent && self.helpers.is_running(&id));
            if want && !self.helpers.is_running(&id) && !self.helpers.given_up(&id) {
                self.start_helper(&id);
            } else if !want && self.helpers.is_running(&id) {
                self.stop_helper(&id);
            }
            // tell it when its UI comes and goes
            let told = self.helper_seen.get(&id).map(|s| s.1).unwrap_or(false);
            if self.helpers.is_running(&id) && told != on {
                self.helper_send(&id, &serde_json::json!({ "type": "visible", "value": on }));
                if let Some(s) = self.helper_seen.get_mut(&id) {
                    s.1 = on;
                }
            }
        }
    }

    fn start_helper(&mut self, id: &str) {
        let Some(e) = self.exts.get(id).cloned() else { return };
        let Some(h) = e.manifest.helper.clone() else { return };
        let (settings, _) = self.exts.settings_of(&e, &self.store.s);
        let hello = serde_json::json!({
            "type": "hello",
            "api": crate::extensions::manifest::API_VERSION,
            "id": id,
            "settings": settings,
            "data": self.exts.store_of(id).cloned().unwrap_or_default(),
        });
        match self.helpers.start(id, &e.dir, &h.run, &hello, &self.sink) {
            Ok(()) => {
                crate::app_info::log_trace(&format!("extension {} helper started: {}", id, h.run));
                qt::ext_log(id, "log", &format!("helper started: {}", h.run));
                if self.store.s.ext_debug {
                    qt::ext_log(id, "log", &format!("to helper: {}", clip(&hello.to_string())));
                }
                // it's told whether its UI is on screen right after
                if let Some(s) = self.helper_seen.get_mut(id) {
                    s.1 = false;
                }
                self.push_extensions();
            }
            Err(err) => {
                crate::app_info::log_write(&format!("extension {} helper: {}", id, err));
                qt::ext_log(id, "error", &format!("helper: {}", err));
                // (not tried again on every tick)
                self.helpers.give_up(id);
                let note = ToastEvent::system(format!("ext-helper:{}", id), PRI_SYSTEM, 6000)
                    .glyph("extension")
                    .accent(self.tokens().red.to_qml())
                    .title(format!("{} can't start its helper", e.manifest.name))
                    .subtitle(err)
                    .on_click(crate::features::toasts::ToastAction::ExtensionLog(id.to_string()));
                self.post_toast(note);
                self.push_extensions();
            }
        }
    }

    /// Stops an extension's helper; its state goes too.
    pub(crate) fn stop_helper(&mut self, id: &str) {
        if self.helpers.is_running(id) {
            self.helpers.stop(id);
            crate::app_info::log_trace(&format!("extension {} helper stopped", id));
            qt::ext_log(id, "log", "helper stopped");
            self.push_extensions();
        }
        if self.helper_states.remove(id).is_some() {
            qt::set_ext_state(id, &serde_json::json!({}));
        }
    }

    /// One JSON line to an extension's helper (false: none runs). Debug mode logs it.
    pub(crate) fn helper_send(&mut self, id: &str, msg: &serde_json::Value) -> bool {
        let sent = self.helpers.send(id, msg);
        if sent && self.store.s.ext_debug {
            qt::ext_log(id, "log", &format!("to helper: {}", clip(&msg.to_string())));
        }
        sent
    }

    /// Its settings changed: a running helper hears them.
    pub(crate) fn tell_helper_settings(&mut self, id: &str) {
        if !self.helpers.is_running(id) {
            return;
        }
        if let Some(e) = self.exts.get(id).cloned() {
            let (settings, _) = self.exts.settings_of(&e, &self.store.s);
            self.helper_send(id, &serde_json::json!({ "type": "settings", "settings": settings }));
        }
    }

    /// A line from a helper: what it asks for is done as its QML's `ext` would.
    pub(crate) fn helper_line(&mut self, id: &str, gen: u64, line: &str) {
        use crate::extensions::helper::{read_line, FromHelper};
        if self.helpers.current_gen(id) != Some(gen) {
            return;
        }
        if self.store.s.ext_debug {
            qt::ext_log(id, "log", &format!("from helper: {}", clip(line)));
        }
        match read_line(line) {
            Ok(FromHelper::State(v)) => {
                let map = v.as_object().cloned().unwrap_or_default();
                qt::set_ext_state(id, &serde_json::Value::Object(map.clone()));
                self.helper_states.insert(id.to_string(), map);
            }
            Ok(FromHelper::Patch(p)) => {
                let st = self.helper_states.entry(id.to_string()).or_default();
                for (k, v) in p {
                    if v.is_null() {
                        st.remove(&k);
                    } else {
                        st.insert(k, v);
                    }
                }
                let v = serde_json::Value::Object(st.clone());
                qt::set_ext_state(id, &v);
            }
            Ok(FromHelper::Message(name, data)) => qt::emit_ext_message(id, &name, &data),
            Ok(FromHelper::Toast { title, subtitle, glyph }) => {
                self.dispatch_qml_action(&format!("ext:{}:toast", id), serde_json::json!({ "title": title, "subtitle": subtitle, "glyph": glyph }));
            }
            Ok(FromHelper::Notify { title, body }) => {
                self.dispatch_qml_action(&format!("ext:{}:notify", id), serde_json::json!({ "title": title, "body": body }));
            }
            Ok(FromHelper::Store(key, value)) => {
                self.dispatch_qml_action(&format!("ext:{}:store", id), serde_json::json!({ "key": key, "value": value }));
            }
            // its log in Settings (and error.log with FLUX_DEBUG)
            Ok(FromHelper::Log(text)) => {
                crate::app_info::log_trace(&format!("extension {}: {}", id, text));
                qt::ext_log(id, "log", &text);
            }
            // (often a print() meant for a console: stdout is the island's channel)
            Err(e) => {
                crate::app_info::log_write(&format!("extension {} helper: {}", id, e));
                qt::ext_log(id, "warning", &format!("helper: {} (stdout is for JSON lines: print other things to stderr): {}", e, clip(line)));
            }
        }
    }

    /// A helper stopped by itself: it starts again when it's next wanted, unless it keeps
    /// stopping (then a note says so, and it waits until its files change or it's turned on again).
    pub(crate) fn helper_exited(&mut self, id: &str, gen: u64) {
        // its manifest's `restarts` (default 3 a minute)
        let allowed = self.exts.get(id).and_then(|e| e.manifest.helper.as_ref()).map_or(3, |h| h.restarts as usize);
        let (was_current, gave_up) = self.helpers.exited(id, gen, Instant::now(), allowed);
        if !was_current {
            return;
        }
        crate::app_info::log_write(&format!("extension {} helper stopped by itself", id));
        qt::ext_log(
            id,
            "error",
            &if gave_up {
                format!("helper stopped by itself, {} times in a minute: not started again until its files change or it's turned on again (its manifest's helper.restarts)", allowed)
            } else {
                "helper stopped by itself".to_string()
            },
        );
        if self.helper_states.remove(id).is_some() {
            qt::set_ext_state(id, &serde_json::json!({}));
        }
        self.push_extensions();
        if gave_up {
            let name = self.exts.get(id).map(|e| e.manifest.name.clone()).unwrap_or_else(|| id.to_string());
            let note = ToastEvent::system(format!("ext-helper:{}", id), PRI_SYSTEM, 6000)
                .glyph("extension")
                .accent(self.tokens().red.to_qml())
                .title(format!("{}'s helper keeps stopping", name))
                .subtitle("It won't be started again until its files change or it's turned on again (its log in Settings says why)")
                .on_click(crate::features::toasts::ToastAction::ExtensionLog(id.to_string()));
            self.post_toast(note);
        }
    }

    /// The extensions' data that changed, written (one too big to keep: a note says so).
    pub(crate) fn flush_extension_data(&mut self) {
        if !self.exts.has_unsaved() {
            return;
        }
        for (id, kb) in self.exts.flush() {
            let name = self.exts.get(&id).map(|e| e.manifest.name.clone()).unwrap_or_else(|| id.clone());
            let text = format!("its data is over its {} KB, so the last change wasn't saved (data.max_kb in its manifest)", kb);
            qt::ext_log(&id, "error", &format!("ext.store: {}", text));
            let note = ToastEvent::system(format!("ext-store-full:{}", id), PRI_SYSTEM, 5000)
                .glyph("extension")
                .accent(self.tokens().red.to_qml())
                .title(format!("{} keeps too much", name))
                .subtitle(format!("Its data is over {} KB, so the last change wasn't saved", kb))
                .on_click(crate::features::toasts::ToastAction::ExtensionLog(id.clone()));
            self.post_toast(note);
        }
    }
}
