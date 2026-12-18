//! To-do list and its floating / tucked window.

use super::*;
use crate::features::todos;

impl AppController {
    pub(super) fn act_todo(&mut self, action: &str, payload: Value) {
        let list = &mut self.store.todos;
        let trash = &mut self.todo_trash;
        let now = chrono::Local::now().naive_local();
        let clock24 = self.store.s.clock_24h;
        // a repeating to-do ticked off: when it comes back (said in a note)
        let mut moved_on = None;
        let changed = match action {
            // the add field as it's typed: how it will be read ("Fri 12 Dec · pay rent")
            "todo:typed" => {
                if self.todo_field.set(todos::read_back(&val_str(&payload), now, clock24)) {
                    self.push_todos();
                }
                return;
            }
            "todo:add" => {
                self.todo_field.set(String::new());
                todos::add(list, &val_str(&payload), self.store.s.todo_max, now)
            }
            // a due date: {idx, when} ("today", "tomorrow", "nextweek", "" or a typed phrase)
            "todo:schedule" => {
                let idx = payload.get("idx").and_then(|v| v.as_u64()).unwrap_or(usize::MAX as u64) as usize;
                let when = payload.get("when").and_then(|v| v.as_str()).unwrap_or("");
                todos::schedule(list, idx, when, now)
            }
            "todo:toggle" => match todos::toggle(list, val_i64(&payload, -1) as usize, now, clock24) {
                todos::Ticked::Nothing => false,
                todos::Ticked::Toggled => true,
                todos::Ticked::MovedOn(when) => {
                    moved_on = Some(when);
                    true
                }
            },
            "todo:edit" => {
                let idx = payload.get("idx").and_then(|v| v.as_u64()).unwrap_or(usize::MAX as u64) as usize;
                let txt = payload.get("text").and_then(|v| v.as_str()).unwrap_or("");
                if txt.trim().is_empty() {
                    // emptied: deleted, and Undo can bring it back
                    trash.take(list, &[idx])
                } else {
                    todos::edit(list, idx, txt)
                }
            }
            // deletes go to the trash first, so the page's Undo can put them back
            "todo:delete" => {
                let idx = val_i64(&payload, -1);
                idx >= 0 && trash.take(list, &[idx as usize])
            }
            "todo:clearDone" => {
                let done: Vec<usize> = (0..list.len()).filter(|&i| list[i].done).collect();
                trash.take(list, &done)
            }
            "todo:undo" => trash.restore(list),
            // a row dragged to another place: {from, to} (to = where it ends up)
            "todo:move" => {
                let from = payload.get("from").and_then(|v| v.as_u64()).unwrap_or(u64::MAX) as usize;
                let to = payload.get("to").and_then(|v| v.as_u64()).unwrap_or(u64::MAX) as usize;
                to != usize::MAX && todos::move_item(list, from, to)
            }
            // Pop the list out into its own always-on-top window (true), or close it (false).
            // No payload toggles.
            "todo:float" => {
                let on = match payload.get("value") {
                    Some(Value::Bool(b)) => *b,
                    _ => !self.store.s.todo_float,
                };
                self.set_todo_float(on);
                false
            }
            // The window was moved / resized (sent once the drag ends): remember it, no re-push
            // (the window already sits there) and a debounced write.
            "todo:floatGeom" => {
                let s = &mut self.store.s;
                s.todo_float_x = geom(&payload, "x", s.todo_float_x);
                s.todo_float_y = geom(&payload, "y", s.todo_float_y);
                s.todo_float_w = geom(&payload, "w", s.todo_float_w).clamp(240, 900);
                s.todo_float_h = geom(&payload, "h", s.todo_float_h).clamp(200, 1200);
                self.save_soon(400);
                false
            }
            // Tucked into an edge tab (or the tab was slid along the edge): {edge, x, y}.
            // The window already shows it; just remember it (debounced write, no re-push).
            "todo:tuck" => {
                let s = &mut self.store.s;
                s.todo_tucked = true;
                s.todo_tuck_edge = geom(&payload, "edge", s.todo_tuck_edge).clamp(0, 1);
                s.todo_tuck_x = geom(&payload, "x", s.todo_tuck_x);
                s.todo_tuck_y = geom(&payload, "y", s.todo_tuck_y);
                self.save_soon(400);
                false
            }
            "todo:untuck" => {
                self.store.s.todo_tucked = false;
                self.save_soon(400);
                false
            }
            _ => false,
        };
        if changed {
            self.store.save_todos();
            self.push_todos();
            // dated to-dos show on the calendar
            self.push_calendar();
            self.push_island();
        }
        if let Some(when) = moved_on {
            let note = ToastEvent::system("todo-next", PRI_SYSTEM, 2600)
                .glyph("\u{E8EE}")
                .accent(self.tokens().green.to_qml())
                .title("Done for now")
                .subtitle(format!("It comes back {}", when))
                .on_click(ToastAction::OpenPage("todo"));
            self.post_toast(note);
        }
    }

    /// To-dos that ran past their date: one note on the island and in the notification center
    /// (several at once share it). Run once a minute with the reminders; true when the
    /// notification center changed (publishing is the caller's).
    pub(crate) fn note_overdue_todos(&mut self, now: chrono::NaiveDateTime) -> bool {
        let s = &self.store.s;
        let morning = todos::overdue_morning(s.cal_day_reminder_hour);
        let idxs = todos::overdue_notes_due(&self.store.todos, now, s.todo_overdue, morning);
        let Some(note) = todos::overdue_note(&self.store.todos, &idxs, now, s.clock_24h) else { return false };
        todos::mark_overdue_noted(&mut self.store.todos, &idxs, now.date());
        self.store.save_todos();
        let kept = self.inbox.record_todo(&note.title, &note.body, &self.store.s);
        let toast = todos::overdue_toast(&note, &self.store.s, self.tokens().red.to_qml());
        self.post_toast(toast);
        kept
    }

    fn set_todo_float(&mut self, on: bool) {
        if on != self.store.s.todo_float {
            self.store.s.todo_float = on;
            // popping it out always opens the list itself, never a leftover edge tab
            self.store.s.todo_tucked = false;
            self.store.save_settings();
            // windows first: the window reads this flag as it is created by the settings push
            self.windows.set_todo_float_from_island(on);
            self.push_windows();
            self.push_settings();
        }
        if on && self.shell.page == "todo" {
            // the list just moved out: the island closes on it (and drops the page until the
            // window closes; the next open picks its page afresh, never To-do)
            self.collapse();
        }
        // page list changed (To-do left or came back)
        self.push_island();
    }
}

/// A whole-pixel value from the payload (`default` when it's missing).
pub(super) fn geom(payload: &Value, k: &str, default: i32) -> i32 {
    payload.get(k).and_then(|v| v.as_f64()).map(|f| f.round() as i32).unwrap_or(default)
}
