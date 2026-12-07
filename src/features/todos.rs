//! The to-do list: edits (open items stay above done ones), the To-do slice and Home's card. The
//! list itself lives in the store (todos.json); these functions work on it.

use crate::store::{due_of, due_string, AppSettings, TodoItem};
use crate::theme::ThemeTokens;
use crate::when::{self, fmt_day, fmt_time, Repeat};
use chrono::{Duration, NaiveDateTime};
use serde_json::{json, Value};
use std::collections::HashSet;

/// Adds an item above the done ones. A day or time at its end ("pay rent friday", "call bank
/// tomorrow 9am") becomes its due date instead of part of its text (not a repeat: a to-do is done
/// once). False when it's empty or the list is full.
pub fn add(list: &mut Vec<TodoItem>, text: &str, max: i32, now: NaiveDateTime) -> bool {
    let txt = text.trim();
    if txt.is_empty() || list.len() >= max.max(1) as usize {
        return false;
    }
    let mut item = TodoItem::new(txt.to_string());
    if let Some((title, w)) = when::extract(txt, now) {
        if w.repeat == Repeat::None {
            item.text = title;
            item.due = due_string(w.date, w.time);
        }
    }
    let first_done = list.iter().position(|t| t.done).unwrap_or(list.len());
    list.insert(first_done, item);
    true
}

/// Gives an item a due date: "today", "tomorrow", "nextweek", "" (none), or a typed phrase
/// ("fri 3pm"). False when the phrase doesn't read as a day or time.
pub fn schedule(list: &mut [TodoItem], idx: usize, when_text: &str, now: NaiveDateTime) -> bool {
    let Some(it) = list.get_mut(idx) else { return false };
    let today = now.date();
    let due = match when_text.trim().to_ascii_lowercase().as_str() {
        "" | "none" | "clear" => String::new(),
        "today" => due_string(today, None),
        "tomorrow" => due_string(today + Duration::days(1), None),
        "nextweek" => {
            use chrono::Datelike;
            let ahead = 7 - today.weekday().num_days_from_monday() as i64;
            due_string(today + Duration::days(ahead), None)
        }
        typed => match when::parse(typed, now) {
            Some(w) => due_string(w.date, w.time),
            None => return false,
        },
    };
    it.due = due;
    true
}

/// "Today 15:00", "Tomorrow", "Fri 12 Dec", and whether it's overdue / today.
fn due_label(due: &str, now: NaiveDateTime, clock24: bool) -> (String, &'static str) {
    let Some((d, t)) = due_of(due) else { return (String::new(), "") };
    let today = now.date();
    let label = match t {
        Some(t) => format!("{} {}", fmt_day(d, today), fmt_time(t, clock24)),
        None => fmt_day(d, today),
    };
    let state = if d < today || t.is_some_and(|t| d.and_time(t) < now) {
        "overdue"
    } else if d == today {
        "today"
    } else {
        "later"
    };
    (label, state)
}

/// Ticks an item on or off (open items above done ones, each group in its order).
pub fn toggle(list: &mut [TodoItem], idx: usize) -> bool {
    let Some(it) = list.get_mut(idx) else { return false };
    it.done = !it.done;
    list.sort_by_key(|t| t.done);
    true
}

/// New text for an item; empty text deletes it.
pub fn edit(list: &mut Vec<TodoItem>, idx: usize, text: &str) -> bool {
    if idx >= list.len() {
        return false;
    }
    let txt = text.trim();
    if txt.is_empty() {
        list.remove(idx);
    } else {
        list[idx].text = txt.to_string();
    }
    true
}

pub fn delete(list: &mut Vec<TodoItem>, idx: usize) -> bool {
    if idx >= list.len() {
        return false;
    }
    list.remove(idx);
    true
}

pub fn clear_done(list: &mut Vec<TodoItem>) {
    list.retain(|t| !t.done);
}

/// Moves an item to another place in its group (open items stay above done ones): `to` is where
/// it ends up. False when nothing moves.
pub fn move_item(list: &mut Vec<TodoItem>, from: usize, to: usize) -> bool {
    if from >= list.len() {
        return false;
    }
    let first_done = list.iter().position(|t| t.done).unwrap_or(list.len());
    let (lo, hi) = if list[from].done { (first_done, list.len() - 1) } else { (0, first_done.saturating_sub(1)) };
    let to = to.clamp(lo, hi);
    if to == from {
        return false;
    }
    let it = list.remove(from);
    list.insert(to, it);
    true
}

/// What the last delete or "clear done" took off the list, so Undo can put it back where it was.
/// One step, and only for a minute.
#[derive(Default)]
pub struct Trash {
    /// (where it was, the item), in list order
    items: Vec<(usize, TodoItem)>,
    at: Option<std::time::Instant>,
}

impl Trash {
    /// Takes `idxs` off the list into the trash (what was there before is forgotten). False when
    /// none of them is on the list.
    pub fn take(&mut self, list: &mut Vec<TodoItem>, idxs: &[usize]) -> bool {
        let mut idxs: Vec<usize> = idxs.iter().copied().filter(|&i| i < list.len()).collect();
        idxs.sort_unstable();
        idxs.dedup();
        if idxs.is_empty() {
            return false;
        }
        self.items = idxs.iter().map(|&i| (i, list[i].clone())).collect();
        for &i in idxs.iter().rev() {
            list.remove(i);
        }
        self.at = Some(std::time::Instant::now());
        true
    }

    /// Puts the last removal back. False when there's nothing to put back (or it's over a minute old).
    pub fn restore(&mut self, list: &mut Vec<TodoItem>) -> bool {
        let fresh = self.at.is_some_and(|at| at.elapsed() < std::time::Duration::from_secs(60));
        self.at = None;
        if !fresh || self.items.is_empty() {
            self.items.clear();
            return false;
        }
        for (i, it) in self.items.drain(..) {
            let at = i.min(list.len());
            list.insert(at, it);
        }
        // anything added meanwhile may have shifted them: open items stay above done ones
        list.sort_by_key(|t| t.done);
        true
    }
}

pub fn open_count(list: &[TodoItem]) -> usize {
    list.iter().filter(|t| !t.done).count()
}

/// The To-do slice.
pub fn slice(list: &[TodoItem], s: &AppSettings, now: NaiveDateTime) -> Value {
    let total = list.len();
    let done = list.iter().filter(|t| t.done).count();
    let count_lbl = if total == 0 {
        String::new()
    } else if done == total {
        format!("All {} done", total)
    } else {
        format!("{} of {} done", done, total)
    };
    let prog = if total > 0 { done as f64 / total as f64 } else { 0.0 };
    // `key` is stable across edits / reorders so QML can diff rows (and animate them) instead of
    // rebuilding the whole list on every change.
    let mut seen_keys = HashSet::new();
    let rows: Vec<Value> = list
        .iter()
        .enumerate()
        .map(|(idx, it)| {
            let mut key = format!("t{}", it.created);
            let mut n = 1;
            while !seen_keys.insert(key.clone()) {
                n += 1;
                key = format!("t{}-{}", it.created, n);
            }
            let (due, due_state) = due_label(&it.due, now, s.clock_24h);
            json!({
                "key": key, "idx": idx, "text": it.text, "done": it.done, "age": it.age_label(),
                "due": due, "dueState": if it.done { "" } else { due_state },
            })
        })
        .collect();
    json!({
        "items": rows,
        "total": total,
        "done": done,
        "max": s.todo_max,
        "countLabel": count_lbl,
        "progress": prog,
    })
}

/// Home's "Now" card when neither a timer nor a song has it: the first open to-do.
pub fn now_card(list: &[TodoItem], t: &ThemeTokens) -> Value {
    let open: Vec<&TodoItem> = list.iter().filter(|t| !t.done).collect();
    let n = open.len();
    let (title, sub) = if let Some(first) = open.first() {
        (
            first.text.clone(),
            if n > 1 {
                format!("{} more to-do{}", n - 1, if n == 2 { "" } else { "s" })
            } else {
                "Last one on the list".to_string()
            },
        )
    } else {
        ("You're all caught up".to_string(), "No to-dos · click to add one".to_string())
    };
    json!({
        "kind": "todo",
        "page": "todo",
        "glyph": "\u{E73E}",
        "title": title,
        "sub": sub,
        "progress": 0.0,
        "showProgress": false,
        "artUrl": "",
        "barColor": t.accent.to_qml(),
        "quickAction": "",
        "quickGlyph": "chevron-right",
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn now() -> NaiveDateTime {
        chrono::NaiveDate::from_ymd_opt(2026, 12, 6).unwrap().and_hms_opt(10, 0, 0).unwrap()
    }

    #[test]
    fn open_items_stay_above_done_ones() {
        let mut l = Vec::new();
        assert!(add(&mut l, "a", 10, now()));
        assert!(add(&mut l, "b", 10, now()));
        assert!(!add(&mut l, "  ", 10, now()));
        toggle(&mut l, 0); // "a" done → goes below "b"
        assert_eq!(l.iter().map(|t| t.text.as_str()).collect::<Vec<_>>(), ["b", "a"]);
        assert!(add(&mut l, "c", 10, now())); // above the done one
        assert_eq!(l.iter().map(|t| t.text.as_str()).collect::<Vec<_>>(), ["b", "c", "a"]);
        assert!(!add(&mut l, "d", 3, now())); // full
        clear_done(&mut l);
        assert_eq!(open_count(&l), 2);
    }

    #[test]
    fn moves_stay_in_their_group() {
        let mut l = Vec::new();
        for t in ["a", "b", "c", "d"] {
            add(&mut l, t, 10, now());
        }
        toggle(&mut l, 3); // d done: a b c | d
        let names = |l: &Vec<TodoItem>| l.iter().map(|t| t.text.clone()).collect::<Vec<_>>().join("");
        assert!(move_item(&mut l, 0, 2));
        assert_eq!(names(&l), "bcad");
        assert!(move_item(&mut l, 2, 0));
        assert_eq!(names(&l), "abcd");
        // an open item can't go below the done ones, nor a done one above the open ones
        assert!(move_item(&mut l, 0, 3));
        assert_eq!(names(&l), "bcad");
        assert!(!move_item(&mut l, 3, 0));
        assert!(!move_item(&mut l, 9, 0));
    }

    #[test]
    fn undo_puts_removed_items_back_where_they_were() {
        let mut l = Vec::new();
        for t in ["a", "b", "c", "d"] {
            add(&mut l, t, 10, now());
        }
        toggle(&mut l, 1); // b done: a c d | b
        toggle(&mut l, 0); // a done: c d | a b (done ones keep their list order)
        let names = |l: &Vec<TodoItem>| l.iter().map(|t| t.text.clone()).collect::<Vec<_>>().join("");
        assert_eq!(names(&l), "cdab");
        let mut trash = Trash::default();
        assert!(trash.take(&mut l, &[1]));
        assert_eq!(names(&l), "cab");
        assert!(trash.restore(&mut l));
        assert_eq!(names(&l), "cdab");
        assert!(!trash.restore(&mut l)); // one step only
        // clearing the done ones, then undo (with a task added meanwhile)
        let done: Vec<usize> = (0..l.len()).filter(|&i| l[i].done).collect();
        assert!(trash.take(&mut l, &done));
        assert_eq!(names(&l), "cd");
        add(&mut l, "e", 10, now());
        assert!(trash.restore(&mut l));
        assert_eq!(names(&l), "cdeab");
    }

    #[test]
    fn due_dates_from_words() {
        let mut l = Vec::new();
        add(&mut l, "pay rent friday", 10, now());
        assert_eq!((l[0].text.as_str(), l[0].due.as_str()), ("pay rent", "2026-12-11"));
        add(&mut l, "water plants every day", 10, now());
        assert_eq!((l[1].text.as_str(), l[1].due.as_str()), ("water plants every day", ""));
        assert!(schedule(&mut l, 1, "tomorrow 3pm", now()));
        assert_eq!(l[1].due, "2026-12-07 15:00");
        assert!(!schedule(&mut l, 1, "whenever", now()));
        assert!(schedule(&mut l, 1, "", now()));
        assert_eq!(l[1].due, "");
        assert!(schedule(&mut l, 0, "today", now()));
        assert_eq!(due_label(&l[0].due, now(), true), ("Today".to_string(), "today"));
        assert_eq!(due_label("2026-12-05", now(), true).1, "overdue");
        let v = slice(&l, &AppSettings::default(), now());
        assert_eq!(v["items"][0]["due"], "Today");
    }
}
