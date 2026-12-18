//! Publishing: one `push_*` per QML slice. Each asks its subsystem for the JSON and hands it to
//! the bridge; the Settings slice (settings plus what the services report) is composed here.

use super::*;
use crate::app_info::{data_dir, REPO, VERSION};
use crate::features::notifications::is_muted;
use crate::features::pages::{label_glyph, HOME_SHORTCUT_CATALOG};
use crate::features::{theme, todos};
use crate::launcher::purity_bits;
use crate::qt::SliceId;
use crate::store::{is_startup, DEFAULT_HOTKEYS, DEFAULT_PROMPT};
use serde_json::{json, Value};

impl AppController {
    pub fn push_all_slices(&mut self) {
        // FLUX_DEBUG: a slice that takes more than 5 ms to build is named in the log
        fn timed(c: &mut AppController, name: &str, f: fn(&mut AppController)) {
            let t = Instant::now();
            f(c);
            let ms = t.elapsed().as_millis();
            if ms > 5 {
                crate::app_info::log_trace(&format!("slow slice: {} {} ms", name, ms));
            }
        }
        timed(self, "theme", |c| c.push_theme());
        timed(self, "settings", |c| c.push_settings());
        timed(self, "media", |c| c.push_media());
        timed(self, "timer", |c| c.push_timer());
        timed(self, "todos", |c| c.push_todos());
        timed(self, "shelf", |c| c.push_shelf());
        timed(self, "stats", |c| c.push_stats());
        timed(self, "ai", |c| c.push_ai());
        timed(self, "games", |c| c.push_games());
        timed(self, "launcher", |c| c.push_launcher());
        timed(self, "wallpapers", |c| c.push_wallpapers());
        timed(self, "activeEvent", |c| c.push_active_event());
        timed(self, "windows", |c| c.push_windows());
        timed(self, "island", |c| c.push_island());
        timed(self, "lyrics", |c| c.push_lyrics());
        timed(self, "calendar", |c| c.push_calendar());
        timed(self, "notifications", |c| c.push_notifications());
        timed(self, "extensions", |c| c.push_extensions());
        qt::sync_tray(self.dnd_now(), self.toggles.caffeine());
    }

    pub fn push_theme(&self) {
        qt::set_slice(SliceId::Theme, &theme::slice(&self.store.s, self.walls.seed(), &self.comfort_fx()));
    }

    pub fn push_media(&self) {
        let v = self.media.slice(Instant::now(), self.svc.volume(), self.waveform_now());
        qt::set_slice(SliceId::Media, &v);
    }

    pub fn push_lyrics(&self) {
        qt::set_slice(SliceId::Lyrics, &self.lyrics.slice(&self.store.s));
    }

    pub fn push_timer(&self) {
        qt::set_slice(SliceId::Timer, &self.timer.slice(&self.store.s));
    }

    pub fn push_todos(&self) {
        let now = chrono::Local::now().naive_local();
        qt::set_slice(SliceId::Todos, &todos::slice(&self.store.todos, &self.store.s, now, self.todo_field.read()));
    }

    pub fn push_calendar(&self) {
        let now = chrono::Local::now().naive_local();
        let v = self.calendar.slice(&self.store.schedule, &self.store.todos, &self.store.s, now);
        qt::set_slice(SliceId::Calendar, &v);
    }

    pub fn push_notifications(&mut self) {
        let v = self.inbox.slice(&self.store.s);
        qt::set_slice(SliceId::Notifications, &v);
    }

    pub fn push_extensions(&self) {
        let mut v = self.exts.slice(&self.store.s);
        // each helper's status (the helpers are the controller's, not the subsystem's)
        if let Some(list) = v.get_mut("list").and_then(|l| l.as_array_mut()) {
            for row in list {
                let id = row.get("id").and_then(|x| x.as_str()).unwrap_or_default().to_string();
                if row.get("helper").and_then(|h| h.get("run")).is_some() {
                    let status = if !self.store.s.ext_helpers {
                        "off: helper programs are turned off (Switches)"
                    } else if self.helpers.is_running(&id) {
                        "running"
                    } else if self.helpers.given_up(&id) {
                        "stopped: it kept stopping or couldn't start"
                    } else {
                        "not running"
                    };
                    row["helper"]["status"] = serde_json::Value::from(status);
                }
            }
        }
        qt::set_slice(SliceId::Extensions, &v);
    }

    /// Rebuilds the Shelf's file list (slow: thumbnails) and sends the slice.
    pub fn push_shelf(&mut self) {
        self.shelf.rebuild(&mut self.store.s.shelf_items);
        self.publish_shelf();
    }

    /// Sends the Shelf slice with the cached file list (cheap: every copy can call it).
    pub fn publish_shelf(&self) {
        crate::features::clipboard::sync_thumbs(self.clip.history());
        qt::set_slice(SliceId::Shelf, &self.shelf.slice(&self.store.s, self.clip.history()));
    }

    /// Fresh System stats (a temperature read starts on a worker) and the slice.
    pub(crate) fn refresh_stats(&mut self) {
        self.system.refresh(&self.sink);
        self.push_stats();
    }

    pub fn push_stats(&self) {
        qt::set_slice(SliceId::Stats, &self.system.slice(&self.tokens()));
    }

    pub fn push_ai(&self) {
        qt::set_slice(SliceId::Ai, &self.ai.slice(&self.store.s, &self.tokens()));
    }

    pub fn push_games(&self) {
        let js = self.games.to_json(&self.store.s, &self.tokens(), Instant::now());
        qt::set_slice(SliceId::Games, &js);
    }

    /// Runs the launcher's search for its query and sends the slice.
    pub fn push_launcher(&mut self) {
        self.launcher.refresh(&self.store.s);
        qt::set_slice(SliceId::Launcher, &self.launcher.slice(&self.store.s));
    }

    pub fn push_wallpapers(&self) {
        qt::set_slice(SliceId::Wallpapers, &self.walls.slice(&self.store.s));
    }

    pub fn push_active_event(&self) {
        qt::set_slice(SliceId::ActiveEvent, &self.toasts.slice(Instant::now(), self.hover_paused()));
    }

    pub fn push_windows(&self) {
        let mut v = self.windows.slice(self.svc.updater_snapshot(), self.store.first_run);
        // Settings → About's "What's new": this version's notes, only while Settings is open
        if self.windows.settings_open() {
            if let (Some(n), Some(o)) = (crate::whats_new::notes_for(VERSION), v.as_object_mut()) {
                let t = self.tokens();
                let style = crate::markdown::MdStyle {
                    accent: &t.accent.to_qml(),
                    code_bg: &t.raised.to_qml(),
                    muted: &t.text2.to_qml(),
                    mono_font: "JetBrainsMono Nerd Font",
                };
                o.insert(
                    "whatsNew".into(),
                    json!({
                        "version": n.version,
                        "date": n.date,
                        "blocks": crate::markdown::markdown_to_json(&n.markdown, &style),
                    }),
                );
            }
        }
        qt::set_slice(SliceId::Windows, &v);
    }

    /// The Settings slice: every setting (settings.json names) plus lists and statuses the
    /// Settings window shows.
    pub fn push_settings(&self) {
        let s = &self.store.s;
        let hk_rows: Vec<Value> = DEFAULT_HOTKEYS
            .iter()
            .map(|&(id, def_combo, label)| {
                json!({
                    "id": id,
                    "label": label,
                    "combo": s.hotkeys.get(id).cloned().unwrap_or_default(),
                    "defaultCombo": def_combo,
                    "conflict": self.svc.hotkeys.failed.contains(id),
                })
            })
            .collect();

        let page_rows: Vec<Value> = self
            .ordered_pages(true)
            .iter()
            .map(|k| {
                let (mut lbl, glyph) = label_glyph(&self.pages, k);
                let note = match k.as_str() {
                    "home" => "Always on",
                    "media" => "Only while something is playing",
                    _ => "",
                };
                if k == "ai" {
                    lbl = "AI chat".to_string();
                }
                let info = self.pages.get(k);
                json!({
                    "key": k,
                    "label": lbl,
                    "glyph": glyph,
                    "note": note,
                    "visible": k == "home" || !s.hidden_pages.contains(k),
                    "canHide": k != "home",
                    // Settings → Advanced → Page loading: what it does now, and its own default
                    "load": info.map(|p| crate::features::pages::effective_load(p, s)).unwrap_or_default().to_json(),
                    "loadDefault": info.map(|p| p.load).unwrap_or_default().to_json(),
                    "extension": info.map(|p| p.extension.clone()).unwrap_or_default(),
                })
            })
            .collect();

        let ext_tiles = self.exts.tiles(s);
        let ext_keys: Vec<String> = ext_tiles.iter().map(|t| t.key.clone()).collect();
        let active_tiles = pages::home_shortcuts(s, &ext_keys);
        // the catalog's tiles, then your commands (config file), then the extensions'
        let tile_catalog: Vec<Value> = HOME_SHORTCUT_CATALOG
            .iter()
            .map(|&(id, glyph, label)| (id.to_string(), glyph.to_string(), label.to_string()))
            .chain(s.commands.iter().map(|(name, line)| (name.clone(), pages::command_glyph(line).to_string(), pages::command_label(name))))
            .chain(ext_tiles.iter().map(|t| (t.key.clone(), t.icon.clone(), t.label.clone())))
            .map(|(id, glyph, label)| {
                let order = active_tiles.iter().position(|x| x == &id).map(|i| (i + 1) as i32).unwrap_or(0);
                json!({ "id": id, "glyph": glyph, "label": label, "selected": order > 0, "order": order })
            })
            .collect();

        let recent_chips: Vec<Value> = self
            .svc
            .notify
            .as_ref()
            .map(|n| n.recent_apps())
            .unwrap_or_default()
            .into_iter()
            .map(|app| {
                let muted = is_muted(&app, &s.notify_muted);
                json!({ "name": app, "muted": muted })
            })
            .collect();

        let mut raw = serde_json::to_value(s).unwrap_or_else(|_| json!({}));
        if let Some(obj) = raw.as_object_mut() {
            let svc = &self.svc;
            // the file's problems, and values it allows that mean nothing (a page's loading mode …)
            let mut config_problems = self.store.conf.problems();
            config_problems.extend(crate::features::pages::load_problems(s));
            let extra = json!({
                "startup": is_startup(),
                "hotkeyRows": hk_rows,
                "pageRows": page_rows,
                "homeCatalog": tile_catalog,
                // your commands (config file only, so not in the settings fields)
                "userCommands": s.commands.keys().cloned().collect::<Vec<String>>(),
                "recentNotifyApps": recent_chips,
                "notifyStatus": self.notes.status(),
                // Windows' own Do not disturb: on now, and whether this Windows lets the island see it
                "windowsDnd": self.notes.windows_dnd(),
                "windowsDndWatched": self.windows_dnd.is_some(),
                // calm motion and power saving: what Windows says, what the island does about it
                "comfort": self.comfort.status(s),
                "notifyMutedCsv": s.notify_muted.join(", "),
                "audioAvailable": svc.audio.as_ref().is_some_and(|a| a.available),
                "brightnessAvailable": svc.brightness.as_ref().is_some_and(|b| b.is_available()),
                "mediaAvailable": svc.media.as_ref().is_some_and(|m| m.is_available()),
                "btAvailable": svc.bt.as_ref().is_some_and(|b| b.available),
                "appsIndexedCount": self.launcher.apps().apps.len(),
                // the launcher's file index: how many names (-1 before the first build), building now
                "fileIndexCount": self.launcher.files_status().0.map_or(-1, |n| n as i64),
                "fileIndexBusy": self.launcher.files_status().1,
                "dataDir": data_dir().to_string_lossy(),
                "configProblems": config_problems,
                // Settings → Advanced → Performance: the last start, and memory now
                "perf": {
                    "startupMs": crate::app_info::startup_ms().map_or(-1, |m| m as i64),
                    "memoryMb": crate::app_info::private_mb(),
                },
                "version": VERSION,
                "appName": crate::app_info::APP_NAME,
                "repo": REPO,
                "defaultPrompt": DEFAULT_PROMPT,
                "hasWallhavenKey": !crate::store::unprotect(&s.wallhaven_key_enc).is_empty(),
                "wallhavenPurityBitsResolved": purity_bits(s),
                // Settings → Home → Weather: what the city resolved to, or why it didn't
                "weatherStatus": self.weather.status_text(&s.weather_city),
                "weatherOk": self.weather.has_reading(),
            });
            if let Value::Object(extra) = extra {
                obj.extend(extra);
            }
        }
        qt::set_slice(SliceId::Settings, &raw);
    }
}
