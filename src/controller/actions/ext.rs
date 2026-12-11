//! Extensions: what an extension's QML asks for (`ext:<id>:<verb>`, from its `ext` object) and
//! Settings → Extensions (`extensions:<verb>`). See docs/extensions/.

use super::*;
use crate::extensions::{registry, scaffold};
use crate::features::extensions as fx;
use crate::launcher::shell_open;

impl AppController {
    pub(super) fn act_ext(&mut self, action: &str, payload: Value) {
        if let Some(rest) = action.strip_prefix("extensions:") {
            self.act_extensions(rest, payload);
            return;
        }
        // ext:<id>:<verb>
        let Some((id, verb)) = action.strip_prefix("ext:").and_then(|r| r.split_once(':')) else { return };
        let id = id.to_string();
        // only an extension that runs may ask (one turned off a moment ago has nothing to say)
        if !self.exts.is_loaded(&self.store.s, &id) {
            return;
        }
        match verb {
            // { key, value }: kept between runs (null removes it)
            "store" => {
                let key = payload.get("key").and_then(|v| v.as_str()).unwrap_or("");
                let value = payload.get("value").cloned().unwrap_or(Value::Null);
                if self.exts.set_store(&self.store.s, &id, key, value) {
                    self.push_extensions();
                    // written its `data.save_ms` after the last change (its own timer: the
                    // settings' writes aren't held up by it)
                    let ms = self.exts.save_delay_ms(&id);
                    self.sched.ext_save_due = Some(Instant::now() + std::time::Duration::from_millis(ms));
                }
            }
            // { key, value }: one of its settings (`ext.setSetting`)
            "setting" => {
                let key = payload.get("key").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let value = payload.get("value").cloned().unwrap_or(Value::Null);
                self.set_extension_setting(&id, &key, &value);
            }
            // its page in Settings, on its settings (`ext.openSettings`)
            "openSettings" => self.show_extension_page(&id, "settings"),
            // { name, data }: to its helper program (`ext.send`)
            "send" => {
                let name = payload.get("name").and_then(|v| v.as_str()).unwrap_or("");
                let data = payload.get("data").cloned().unwrap_or(Value::Null);
                if !self.helper_send(&id, &serde_json::json!({ "type": "message", "name": name, "data": data })) {
                    crate::app_info::log_trace(&format!("extension {}: ext.send(\"{}\") with no helper running", id, name));
                    crate::qt::ext_log(&id, "warning", &format!("ext.send(\"{}\"): its helper isn't running", name));
                }
            }
            "openPage" => self.open_extension(&id),
            // true / false (nothing: open it if it's closed, bring it forward if it's out). From
            // QML a bare value arrives wrapped, { "value": false }: read either way, or the window's
            // own close (and `ext.closeFloat()`) was taken for "open" and the window stayed, empty
            "float" => {
                let on = val_bool(&payload, true);
                if self.exts.set_float_open(&mut self.store.s, &id, on) {
                    self.store.save_settings();
                    self.push_extensions();
                }
            }
            // the window was moved or resized (once the drag ends)
            "floatGeom" => {
                let g = |k: &str| payload.get(k).and_then(|v| v.as_f64()).map(|f| f.round() as i32).unwrap_or(-1);
                fx::set_float_geom(&mut self.store.s, &id, g("x"), g("y"), g("w"), g("h"));
                self.save_soon(400);
            }
            "tuck" => {
                let g = |k: &str| payload.get(k).and_then(|v| v.as_f64()).map(|f| f.round() as i32).unwrap_or(-1);
                fx::set_float_tuck(&mut self.store.s, &id, true, g("edge"), g("x"), g("y"));
                self.save_soon(400);
            }
            "untuck" => {
                fx::set_float_tuck(&mut self.store.s, &id, false, 0, 0, 0);
                self.save_soon(400);
            }
            // one of its games (by the id its manifest gives it)
            "game" => {
                let key = fx::game_key(&id, &val_str(&payload));
                self.open_extension_game(&key);
            }
            // { title, subtitle, glyph }: a note on the island
            "toast" => {
                let s = |k: &str| payload.get(k).and_then(|v| v.as_str()).unwrap_or("").chars().take(160).collect::<String>();
                let glyph = s("glyph");
                let note = ToastEvent::system(format!("ext:{}", id), PRI_SYSTEM, self.store.s.system_ms.max(1500) as u64 * 2)
                    .queueable()
                    .glyph(if glyph.is_empty() { "extension".to_string() } else { glyph })
                    .accent(self.accent())
                    .title(s("title"))
                    .subtitle(s("subtitle"))
                    .on_click(ToastAction::OpenExtension(id.clone()));
                self.post_toast(note);
            }
            // { title, body }: kept on the Notifications page, and shown on the island
            "notify" => {
                let s = |k: &str| payload.get(k).and_then(|v| v.as_str()).unwrap_or("").chars().take(400).collect::<String>();
                let name = self.exts.get(&id).map(|e| e.manifest.name.clone()).unwrap_or_else(|| id.clone());
                if self.inbox.record_ext(&name, &id, &s("title"), &s("body"), &self.store.s) {
                    self.push_notifications();
                    self.push_island();
                }
                let note = ToastEvent::new(format!("ext:{}", id), "notify", crate::features::toasts::PRI_NOTIFICATION, self.store.s.app_notify_ms.max(1500) as u64)
                    .queueable()
                    .glyph("extension")
                    .accent(self.accent())
                    .title(s("title"))
                    .body(s("body"))
                    .app_name(name)
                    .on_click(ToastAction::OpenExtension(id.clone()));
                self.post_toast(note);
            }
            // one of your commands (the config file's `commands`)
            "run" => {
                let name = val_str(&payload);
                if !self.run_user_command(&name) {
                    crate::app_info::log_write(&format!("extension {} asked for a command that isn't there: {}", id, name));
                }
            }
            _ => {}
        }
    }

    /// Settings → Extensions and `--ipc ext …`.
    fn act_extensions(&mut self, verb: &str, payload: Value) {
        match verb {
            // { id, on }
            "load" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let on = payload.get("on").and_then(|v| v.as_bool()).unwrap_or(true);
                if self.exts.set_loaded(&mut self.store.s, &id, on) {
                    if on {
                        self.helpers.forgive(&id);
                        // one from GitHub: Settings asked first; from now on it's trusted
                        self.exts.mark_trusted(&id);
                    } else {
                        self.stop_helper(&id);
                    }
                    self.store.save_settings();
                    self.extensions_changed(false);
                }
            }
            // [id]: look again; an id: build its QML again too
            "reload" => {
                let id = val_str(&payload);
                if !id.is_empty() {
                    self.exts.bump(&id);
                    // as when its files change: its helper starts over, with another chance
                    self.stop_helper(&id);
                    self.helpers.forgive(&id);
                    crate::qt::ext_log(&id, "log", "reloaded");
                }
                self.extensions_changed(true);
            }
            // [id]: its folder (none: where installed extensions live)
            "openFolder" => {
                let id = val_str(&payload);
                let dir = self.exts.found().iter().find(|e| e.id() == id).map(|e| e.dir.clone()).unwrap_or_else(|| {
                    let root = self.exts.installed_root().to_path_buf();
                    let _ = std::fs::create_dir_all(&root);
                    root
                });
                shell_open(&dir.to_string_lossy());
            }
            // { target }: "owner/repo[@branch][/folder]" from GitHub: downloaded and read, then
            // Settings shows what it can do and asks
            "install" => {
                let target = payload.get("target").and_then(|v| v.as_str()).map(String::from).unwrap_or_else(|| val_str(&payload));
                self.install_extension(&target);
            }
            // [folder] (or { folder }): one from a folder on your PC (none: Windows' folder
            // picker); copied and read, then Settings asks as for one from GitHub
            "import" => {
                let folder = payload.get("folder").and_then(|v| v.as_str()).map(String::from).unwrap_or_else(|| val_str(&payload));
                self.import_extension(&folder);
            }
            // the answer to the one waiting: { on }: install it, trusted (and turn it on, or not)
            "trust" => {
                let on = payload.get("on").and_then(|v| v.as_bool()).unwrap_or(false);
                self.answer_review(true, on);
            }
            // don't install it (an update: keep the copy you have)
            "discard" => self.answer_review(false, false),
            // its files, to read them yourself first
            "reviewFolder" => self.open_review_folder(),
            // id: from where it came
            "update" => {
                if let Some(t) = self.exts.source_target(&val_str(&payload)) {
                    self.install_extension(&t);
                }
            }
            "checkUpdates" => self.check_extension_updates(),
            // id
            "remove" => self.remove_extension(&val_str(&payload)),
            // id: Settings → Extensions on its page, at its log
            "showLog" => self.show_extension_log(&val_str(&payload)),
            // { id, tab } (or an id: its settings): Settings → Extensions on its page
            "show" => {
                let id = payload.get("id").and_then(|v| v.as_str()).map(String::from).unwrap_or_else(|| val_str(&payload));
                let tab = payload.get("tab").and_then(|v| v.as_str()).unwrap_or("settings").to_string();
                self.show_extension_page(&id, &tab);
            }
            // { id, key, value }: one of its settings, from its page in Settings (on or off)
            "setting" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let key = payload.get("key").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let value = payload.get("value").cloned().unwrap_or(Value::Null);
                self.set_extension_setting(&id, &key, &value);
            }
            // { id, key }: a folder or file setting, picked in Windows' dialog
            "pick" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let key = payload.get("key").and_then(|v| v.as_str()).unwrap_or("").to_string();
                self.pick_extension_path(&id, &key);
            }
            // the Flux SDK's files for an editor, written afresh, their folder opened
            "sdk" => {
                let dir = crate::extensions::sdk::default_dir();
                match crate::extensions::sdk::write(&dir, true) {
                    Ok(_) => shell_open(&dir.to_string_lossy()),
                    Err(e) => {
                        let note = ToastEvent::system("ext-sdk", PRI_SYSTEM, 5000)
                            .glyph("extension")
                            .accent(self.tokens().red.to_qml())
                            .title("The SDK files weren't written")
                            .subtitle(e);
                        self.post_toast(note);
                    }
                }
            }
            // { id, text }: an error in its QML or its helper, from the bridge (only in debug mode)
            "error" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let text: String = payload.get("text").and_then(|v| v.as_str()).unwrap_or("").chars().take(200).collect();
                if self.store.s.ext_debug && self.exts.may_toast_error(&id, Instant::now()) {
                    let name = self.exts.get(&id).map(|e| e.manifest.name.clone()).unwrap_or_else(|| id.clone());
                    let note = ToastEvent::system(format!("ext-error:{}", id), PRI_SYSTEM, 6000)
                        .glyph("extension")
                        .accent(self.tokens().red.to_qml())
                        .title(format!("{}: error", name))
                        .subtitle(text)
                        .on_click(ToastAction::ExtensionLog(id.clone()));
                    self.post_toast(note);
                }
            }
            // { id, kind }: a starter, loaded as one being developed, its folder opened
            "new" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("").trim().to_ascii_lowercase();
                let kind = payload.get("kind").and_then(|v| v.as_str()).unwrap_or("page");
                match scaffold::create(&registry::installed_root(), &id, kind) {
                    Ok(dir) => {
                        // editors: .qmlls.ini pointing at the Flux SDK's files
                        if let Err(e) = crate::extensions::sdk::set_up_folder(&dir) {
                            crate::app_info::log_write(&format!("extension {}: no editor support: {}", id, e));
                        }
                        self.develop_extension(&dir, &id);
                        shell_open(&dir.to_string_lossy());
                    }
                    Err(e) => {
                        let note = ToastEvent::system("ext-new", PRI_SYSTEM, 5000)
                            .glyph("extension")
                            .accent(self.tokens().red.to_qml())
                            .title("No new extension")
                            .subtitle(e);
                        self.post_toast(note);
                    }
                }
            }
            _ => {}
        }
    }

    /// A folder with an extension being written: loaded from there, and reloaded as its files
    /// change (`extensions:dev` gets the folder, `extensions:load` its id).
    pub(crate) fn develop_extension(&mut self, dir: &std::path::Path, id: &str) {
        let path = dir.to_string_lossy().into_owned();
        if !self.store.s.ext_dev.iter().any(|d| d.eq_ignore_ascii_case(&path)) {
            self.store.s.ext_dev.push(path);
        }
        self.exts.rescan(&self.store.s);
        self.exts.set_loaded(&mut self.store.s, id, true);
        self.store.save_settings();
        self.extensions_changed(false);
    }

    /// An extension's page, or (without one) its floating window.
    pub(crate) fn open_extension(&mut self, id: &str) {
        if self.page_known(id) {
            self.expand(Some(id), true);
        } else if self.exts.set_float_open(&mut self.store.s, id, true) {
            self.store.save_settings();
            self.push_extensions();
        }
    }

    /// One of a loaded extension's games, on the Games page.
    pub(crate) fn open_extension_game(&mut self, key: &str) {
        let Some(height) = self.exts.game(&self.store.s, key).map(|(_, g)| g.height) else { return };
        self.games.open_external(key, height);
        self.push_games();
        if self.shell.showing("games") {
            self.push_island();
        } else {
            self.expand(Some("games"), true);
        }
    }

    /// `--ipc ext <verb> …`
    pub(crate) fn ipc_ext(&mut self, args: &[String]) {
        let verb = args.first().map(|s| s.to_ascii_lowercase()).unwrap_or_default();
        let arg = args.get(1).cloned().unwrap_or_default();
        match verb.as_str() {
            "load" | "unload" => {
                self.act_extensions("load", serde_json::json!({ "id": arg, "on": verb == "load" }));
            }
            "reload" => self.act_extensions("reload", Value::from(arg)),
            "dev" => {
                let dir = std::path::PathBuf::from(&arg);
                match crate::extensions::manifest::Manifest::read(&dir) {
                    Ok(m) => self.develop_extension(&dir, &m.id),
                    Err(p) => crate::app_info::log_write(&format!("--ipc ext dev {}: {}", arg, p.join("; "))),
                }
            }
            "new" => {
                let kind = args.get(2).cloned().unwrap_or_else(|| "page".into());
                self.act_extensions("new", serde_json::json!({ "id": arg, "kind": kind }));
            }
            "open" => self.open_extension(&arg),
            "float" => self.act_ext(&format!("ext:{}:float", arg), Value::Null),
            "game" => {
                let game = args.get(2).cloned().unwrap_or_default();
                self.open_extension_game(&fx::game_key(&arg, &game));
            }
            "folder" => self.act_extensions("openFolder", Value::from(arg)),
            "sdk" => self.act_extensions("sdk", Value::Null),
            "log" => self.show_extension_log(&arg),
            "settings" => self.show_extension_page(&arg, "settings"),
            // debug mode: on | off | toggle (nothing)
            "debug" => {
                let on = match arg.to_ascii_lowercase().as_str() {
                    "on" | "true" | "1" => true,
                    "off" | "false" | "0" => false,
                    _ => !self.store.s.ext_debug,
                };
                self.dispatch_qml_action("settings:set", serde_json::json!({ "key": "ExtDebug", "value": on }));
            }
            "install" => self.install_extension(&arg),
            // a folder (none: the picker): Settings asks before it goes in
            "import" => self.import_extension(&args[1..].join(" ")),
            // an id: that one; none: look for updates
            "update" if arg.is_empty() => self.check_extension_updates(),
            "update" => self.act_extensions("update", Value::from(arg)),
            "remove" => self.remove_extension(&arg),
            _ => {}
        }
    }
}
