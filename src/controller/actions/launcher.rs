//! Launcher overlay (app search, commands, web search).

use super::*;
use crate::launcher::{launch_app_entry, run_terminal_cmd, shell_open, LaunchAction};

impl AppController {
    pub(super) fn act_launcher(&mut self, action: &str, payload: Value) {
        match action {
            "launcher:query" => {
                self.launcher.set_query(val_str(&payload));
                self.push_launcher();
                self.push_island();
            }
            "launcher:moveSel" => {
                if self.launcher.move_sel(val_i64(&payload, 0) as isize) {
                    self.push_launcher();
                }
            }
            // the empty launcher's "All apps" (payload true / false; none toggles): the island
            // grows to the whole list or back to the compact start
            "launcher:browseAll" => {
                // (from QML a bare true / false arrives wrapped: { "value": false })
                let toggled = !self.launcher.browse_all();
                let on = val_bool(&payload, toggled);
                if self.launcher.set_browse_all(on) {
                    self.push_launcher();
                    self.push_island();
                }
            }
            "launcher:setSel" => {
                if self.launcher.set_sel(val_i64(&payload, 0) as usize) {
                    self.push_launcher();
                }
            }
            // Enter (the selected row) or a click (that row); -1 / nothing selected: nothing
            "launcher:exec" => {
                let sel = self.launcher.selected().map_or(-1, |i| i as i64);
                let idx = if payload.is_null() || payload == Value::Object(Default::default()) {
                    sel
                } else {
                    val_i64(&payload, sel)
                };
                if let Some(res) = usize::try_from(idx).ok().and_then(|i| self.launcher.result(i)) {
                    self.execute_launch_action(res.action);
                }
            }
            "launcher:openApp" => {
                let path = val_str(&payload);
                if !path.is_empty() {
                    self.execute_launch_action(LaunchAction::OpenApp { name: String::new(), path });
                }
            }
            _ => {}
        }
    }

    pub(crate) fn execute_launch_action(&mut self, act: LaunchAction) {
        match act {
            LaunchAction::OpenApp { name: _, path } => {
                launch_app_entry(&path, &mut self.store.s);
                self.store.save_settings();
                self.collapse();
            }
            LaunchAction::OpenUrl(url) => {
                shell_open(&url);
                self.collapse();
            }
            LaunchAction::OpenFile(path) => {
                shell_open(&path);
                self.collapse();
            }
            LaunchAction::RunCommand(name) => {
                self.collapse();
                self.run_user_command(&name);
            }
            LaunchAction::RunCmd(cmd) => {
                run_terminal_cmd(&cmd);
                self.collapse();
            }
            LaunchAction::CopyCalc(ans) => {
                self.clip.suppress(Instant::now(), 1200);
                copy_utf16_clipboard(&ans);
                self.collapse();
            }
            LaunchAction::OpenSettings => {
                self.collapse();
                self.open_settings(None);
            }
            LaunchAction::OpenWallpaper => self.open_overlay("wallpaper"),
            LaunchAction::OpenPage(p) => self.expand(Some(p), true),
            LaunchAction::AddEvent(text) => self.add_schedule_entry(&text),
            LaunchAction::AddTodo(text) => {
                let now = chrono::Local::now().naive_local();
                if crate::features::todos::add(&mut self.store.todos, &text, self.store.s.todo_max, now) {
                    self.store.save_todos();
                    self.push_todos();
                    self.push_calendar();
                    self.expand(Some("todo"), true);
                }
            }
            LaunchAction::StartTimerSecs(secs) => {
                self.start_timer_secs(secs as f64);
                self.expand(Some("timer"), true);
            }
            LaunchAction::StartTimerNamed(secs, label) => {
                self.start_timer_named(secs as f64, &label);
                self.expand(Some("timer"), true);
            }
        }
    }
}
