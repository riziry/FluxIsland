//! Extensions glue: looking for them again (the config file changed, one was made or turned on),
//! the page registry and everything that shows them, the development folders' watcher, and
//! building an extension's QML again when its files change.

use super::*;
use crate::features::toasts::{ToastEvent, PRI_SYSTEM};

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
            crate::app_info::log_trace(&format!("extension {} reloaded", id));
        }
        self.extensions_changed(false);
    }

    /// The extensions' data that changed, written (one too big to keep: a note says so).
    pub(crate) fn flush_extension_data(&mut self) {
        if self.exts.has_unsaved() && !self.exts.flush() {
            let note = ToastEvent::system("ext-store-full", PRI_SYSTEM, 5000)
                .glyph("extension")
                .accent(self.tokens().red.to_qml())
                .title("An extension keeps too much")
                .subtitle(format!(
                    "Its data is over {} KB, so the last change wasn't saved",
                    crate::extensions::store::MAX_BYTES / 1024
                ));
            self.post_toast(note);
        }
    }
}
