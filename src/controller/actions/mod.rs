//! Action dispatcher for QML (`Backend.dispatch(action, payload)`) and CLI `--ipc` commands.
//!
//! `dispatch_qml_action` routes an action by its prefix (`media:play` → `media.rs`), so each
//! page's actions live in their own file. A handler reads its payload, asks the subsystem that owns
//! the state to change it, and re-publishes what changed.
//!
//! | prefix                                  | file           |
//! |-----------------------------------------|----------------|
//! | `island:` `clipboard:` `event:` `osd:`  | island.rs      |
//! | `page:` `home:` `tray:`                 | pages.rs       |
//! | `media:` `lyrics:`                      | media.rs       |
//! | `timer:`                                | timer.rs       |
//! | `todo:`                                 | todo.rs        |
//! | `shelf:` `clip:`                        | shelf.rs       |
//! | `ai:`                                   | ai.rs          |
//! | `game:`                                 | games.rs       |
//! | `launcher:`                             | launcher.rs    |
//! | `wall:`                                 | wallpaper.rs   |
//! | `settings:`                             | settings.rs    |
//! | `wizard:` `updater:`                    | setup.rs       |
//! | `ext:<id>:` `extensions:`               | ext.rs         |
//!
//! `--ipc` commands are in ipc.rs; Caffeine / Do Not Disturb in toggles.rs.

mod ai;
mod calendar;
mod ext;
mod games;
mod ipc;
mod island;
mod launcher;
mod media;
mod pages;
mod settings;
mod setup;
mod shelf;
mod timer;
mod todo;
mod toggles;
mod wallpaper;

use super::AppController;
use crate::features::toasts::{ToastAction, ToastEvent, PRI_SYSTEM};
use crate::qt;
use serde_json::Value;
use std::time::{Duration, Instant};

fn val_str(v: &Value) -> String {
    if let Some(s) = v.as_str() {
        return s.to_string();
    }
    if let Some(s) = v.get("value").and_then(|x| x.as_str()) {
        return s.to_string();
    }
    if let Some(n) = v.get("value").and_then(|x| x.as_i64()) {
        return n.to_string();
    }
    if let Some(f) = v.get("value").and_then(|x| x.as_f64()) {
        return f.to_string();
    }
    String::new()
}

fn val_i64(v: &Value, default: i64) -> i64 {
    v.as_i64()
        .or_else(|| v.get("value").and_then(|x| x.as_i64()))
        .or_else(|| v.get("value").and_then(|x| x.as_f64()).map(|f| f as i64))
        .unwrap_or(default)
}

fn val_f64(v: &Value, default: f64) -> f64 {
    v.as_f64()
        .or_else(|| v.get("value").and_then(|x| x.as_f64()))
        .or_else(|| v.get("value").and_then(|x| x.as_i64()).map(|i| i as f64))
        .unwrap_or(default)
}

fn val_bool(v: &Value, default: bool) -> bool {
    v.as_bool()
        .or_else(|| v.get("value").and_then(|x| x.as_bool()))
        .unwrap_or(default)
}

impl AppController {
    pub fn dispatch_qml_action(&mut self, action: &str, payload: Value) {
        let now = Instant::now();
        let domain = action.split(':').next().unwrap_or("");
        match domain {
            "island" | "clipboard" | "event" | "osd" => self.act_island(action, payload, now),
            "page" | "home" | "tray" => self.act_pages(action, payload),
            "media" | "lyrics" => self.act_media(action, payload, now),
            "timer" => self.act_timer(action, payload),
            "todo" => self.act_todo(action, payload),
            "cal" => self.act_calendar(action, payload),
            "notif" => self.act_notifications(action, payload),
            "shelf" | "clip" => self.act_shelf(action, payload, now),
            "ai" => self.act_ai(action, payload),
            "game" => self.act_games(action, payload, now),
            "launcher" => self.act_launcher(action, payload),
            "wall" => self.act_wallpaper(action, payload),
            "settings" => self.act_settings(action, payload, now),
            "wizard" | "updater" => self.act_setup(action, payload),
            "ext" | "extensions" => self.act_ext(action, payload),
            _ => {}
        }
    }

    pub fn execute_hotkey_action(&mut self, act: &str) {
        match act {
            "toggle" => {
                if self.shell.is_open() {
                    self.collapse();
                } else {
                    self.expand(None, true);
                }
            }
            "launcher" | "wallpaper" => self.toggle_overlay(act),
            "pauseTimer" => self.toggle_timer_pause(),
            "dismiss" => self.dismiss_toast(),
            "dnd" => self.toggle_do_not_disturb(),
            // the list of every shortcut, on the island
            "shortcuts" => self.toggle_overlay("shortcuts"),
            "settings" => {
                if self.windows.settings_open() {
                    self.windows.close_settings();
                    self.push_windows();
                } else {
                    self.open_settings(None);
                }
            }
            page if self.page_known(page) => {
                if self.shell.showing(page) {
                    self.collapse();
                } else {
                    self.expand(Some(page), true);
                }
            }
            // a shortcut for one of your commands (config file)
            name => {
                self.run_user_command(name);
            }
        }
    }

    /// Runs one of the user's commands (config file: `commands { name = … }`). False when there's
    /// no command of that name.
    pub(crate) fn run_user_command(&mut self, name: &str) -> bool {
        let Some(line) = self.store.s.commands.get(&name.to_ascii_lowercase()).cloned() else {
            return false;
        };
        crate::app_info::log_trace(&format!("command {}: {}", name, line));
        crate::launcher::run_command_line(&line);
        true
    }
}

/// Puts text on the clipboard (the launcher's calculator answer, the Shelf's paths).
fn copy_utf16_clipboard(text: &str) {
    use windows::Win32::Foundation::HWND;
    use windows::Win32::System::DataExchange::{
        CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData,
    };
    use windows::Win32::System::Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE};

    unsafe {
        if OpenClipboard(HWND::default()).is_err() {
            return;
        }
        let _ = EmptyClipboard();
        let wide: Vec<u16> = text.encode_utf16().chain(std::iter::once(0)).collect();
        if let Ok(hmem) = GlobalAlloc(GMEM_MOVEABLE, wide.len() * 2) {
            let ptr = GlobalLock(hmem) as *mut u16;
            if !ptr.is_null() {
                std::ptr::copy_nonoverlapping(wide.as_ptr(), ptr, wide.len());
                let _ = GlobalUnlock(hmem);
                let _ = SetClipboardData(13, windows::Win32::Foundation::HANDLE(hmem.0));
            }
        }
        let _ = CloseClipboard();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The bridge hands a bare value from QML over wrapped (`Backend.dispatch("x", false)` arrives
    /// as `{ "value": false }`): a handler that matches the payload itself as a bool or a string
    /// never sees it, and takes its default instead (an extension's window that wouldn't close,
    /// the launcher's list that toggled rather than closed). Read them through `val_bool`,
    /// `val_str`, … (or `.get("value")` first; a bare value after that is fine, for `--ipc`).
    #[test]
    fn actions_read_bare_values_the_way_qml_sends_them() {
        assert!(!val_bool(&serde_json::json!({ "value": false }), true));
        assert!(!val_bool(&Value::Bool(false), true));
        assert!(val_bool(&serde_json::json!({}), true));
        assert_eq!(val_str(&serde_json::json!({ "value": "snake" })), "snake");

        let bare = regex::Regex::new(r"match &?payload \{\s*Value::(Bool|String)\(|payload\.as_(bool|str|f64|i64|u64)\(\)").unwrap();
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("src/controller/actions");
        let mut wrong = Vec::new();
        for e in std::fs::read_dir(&dir).unwrap().flatten() {
            let path = e.path();
            if path.file_name().is_some_and(|n| n == "mod.rs") || path.extension().is_none_or(|x| x != "rs") {
                continue;
            }
            let src = std::fs::read_to_string(&path).unwrap();
            for m in bare.find_iter(&src) {
                let line_start = src[..m.start()].rfind('\n').map_or(0, |i| i + 1);
                let line = &src[line_start..src[m.start()..].find('\n').map_or(src.len(), |i| m.start() + i)];
                // a fallback after `.get("value")` was tried (`_ => match payload { … }`)
                if line.contains("_ =>") || line.contains("\"value\"") {
                    continue;
                }
                let n = src[..m.start()].matches('\n').count() + 1;
                wrong.push(format!("{}:{}: {}", path.file_name().unwrap().to_string_lossy(), n, line.trim()));
            }
        }
        assert!(wrong.is_empty(), "a bare value read straight from the payload (use val_bool / val_str …):\n{}", wrong.join("\n"));
    }
}
