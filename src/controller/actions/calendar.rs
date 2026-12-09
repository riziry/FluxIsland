//! The Calendar page (`cal:`) and the notification center (`notif:`).

use super::*;
use crate::features::calendar;
use crate::services::notify::open_notification_app;
use chrono::NaiveDate;

impl AppController {
    pub(super) fn act_calendar(&mut self, action: &str, payload: Value) {
        let now = chrono::Local::now().naive_local();
        match action {
            // a day picked on the grid: "2026-12-07"
            "cal:select" => {
                if let Ok(d) = NaiveDate::parse_from_str(&val_str(&payload), "%Y-%m-%d") {
                    self.calendar.select(d);
                }
            }
            // the month before / after: -1 / 1
            "cal:month" => self.calendar.step_month(val_i64(&payload, 0).clamp(-24, 24) as i32),
            // ‹ / ›: a week in the week view, a month in the month view
            "cal:step" => {
                let month_view = self.store.s.cal_view == 1;
                self.calendar.step(val_i64(&payload, 0).clamp(-52, 52) as i32, month_view);
            }
            // "week" | "month" (remembered, like a setting)
            "cal:view" => {
                let v = if val_str(&payload) == "month" { 1 } else { 0 };
                if v != self.store.s.cal_view {
                    self.store.s.cal_view = v;
                    self.store.save_settings();
                    self.push_settings();
                }
            }
            // a day picked in the month view: that day, in the week view
            "cal:pick" => {
                if let Ok(d) = NaiveDate::parse_from_str(&val_str(&payload), "%Y-%m-%d") {
                    self.calendar.select(d);
                }
                if self.store.s.cal_view != 0 {
                    self.store.s.cal_view = 0;
                    self.store.save_settings();
                    self.push_settings();
                }
            }
            // the add field's text, for its read-back
            "cal:preview" => {
                if !self.calendar.set_preview(&val_str(&payload)) {
                    return;
                }
            }
            "cal:today" => self.calendar.go_today(now.date()),
            // typed on the page: "lunch 12:30" on the selected day (a typed day wins)
            "cal:add" => {
                let text = val_str(&payload);
                let day = self.calendar.selected();
                self.calendar.set_preview("");
                match calendar::add_typed(&mut self.store.schedule, &text, day, now) {
                    Some(item) => {
                        if let Some(d) = item.start() {
                            self.calendar.select(d);
                        }
                        self.schedule_changed();
                    }
                    None => return,
                }
            }
            // {id, text}: new words for an entry; empty text removes it
            "cal:edit" => {
                let id = payload.get("id").and_then(|v| v.as_str()).unwrap_or("");
                let text = payload.get("text").and_then(|v| v.as_str()).unwrap_or("");
                if calendar::edit_typed(&mut self.store.schedule, id, text, now) {
                    self.schedule_changed();
                }
            }
            "cal:delete" => {
                if calendar::delete(&mut self.store.schedule, &val_str(&payload)) {
                    self.schedule_changed();
                }
            }
            _ => return,
        }
        self.push_calendar();
    }

    /// The schedule changed: saved, and Home (its next-up card) refreshed.
    pub(crate) fn schedule_changed(&mut self) {
        self.store.save_schedule();
        self.push_island();
    }

    /// Adds an entry from the launcher (`schedule dentist tomorrow 3pm`) and opens the Calendar
    /// page on its day.
    pub(crate) fn add_schedule_entry(&mut self, text: &str) {
        let now = chrono::Local::now().naive_local();
        if let Some(item) = calendar::add_typed(&mut self.store.schedule, text, now.date(), now) {
            if let Some(d) = item.start() {
                self.calendar.select(d);
            }
            self.schedule_changed();
            self.push_calendar();
            self.expand(Some("calendar"), true);
        }
    }

    /// Once a minute: reminders that are due go on the island (and into the notification center),
    /// so do to-dos that ran past their date, and a new day moves the page and the to-dos'
    /// "Today" / "Tomorrow" along.
    pub(crate) fn check_reminders(&mut self) {
        let now = chrono::Local::now().naive_local();
        if self.calendar.roll_day(now.date()) {
            self.push_calendar();
            self.push_todos();
        } else if self.shell.showing("calendar") {
            // what has passed today dims
            self.push_calendar();
        }
        let due = calendar::due_reminders(now, &self.store.schedule, &self.store.todos, &self.store.s);
        let mut noted = false;
        if !due.is_empty() {
            let keys: Vec<String> = due.iter().map(|r| r.key.clone()).collect();
            calendar::mark_reminded(&mut self.store.schedule, &keys, now.date());
            self.store.save_schedule();
            for r in &due {
                let toast = calendar::reminder_toast(r, now, &self.store.s, self.accent());
                self.inbox.record_reminder(&toast.title, &toast.subtitle, &self.store.s);
                self.post_toast(toast);
            }
            noted = true;
        }
        noted |= self.note_overdue_todos(now);
        if noted {
            self.push_notifications();
            self.push_island();
        }
    }

    pub(super) fn act_notifications(&mut self, action: &str, payload: Value) {
        let changed = match action {
            // a click on one: its app comes to the front (a reminder opens the calendar, an
            // overdue to-do the list)
            "notif:open" => {
                let id = val_i64(&payload, -1).max(0) as u64;
                let Some(n) = self.inbox.get(id).cloned() else { return };
                match n.kind.as_str() {
                    "reminder" => self.expand(Some("calendar"), true),
                    "todo" => self.expand(Some("todo"), true),
                    // an extension's note: the extension (its id is kept as the note's app id)
                    "ext" => self.open_extension(&n.aumid),
                    _ => {
                        self.collapse();
                        open_notification_app(&n.aumid, &n.app, &self.launcher.apps().aumid_names, std::process::id());
                    }
                }
                self.inbox.mark_read()
            }
            "notif:dismiss" => self.inbox.dismiss(val_i64(&payload, -1).max(0) as u64),
            "notif:dismissApp" => self.inbox.dismiss_app(&val_str(&payload)),
            "notif:clear" => self.inbox.clear(),
            // the page was on screen: everything on it is read
            "notif:seen" => self.inbox.mark_read(),
            _ => false,
        };
        if changed {
            self.push_notifications();
            // the dock's and Home's unread counts
            self.push_island();
        }
    }
}
