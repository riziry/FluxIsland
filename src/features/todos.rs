//! The to-do list: edits (open items stay above done ones), the To-do slice and Home's card. The
//! list itself lives in the store (todos.json); these functions work on it.

use crate::features::toasts::{ToastAction, ToastEvent, PRI_SYSTEM};
use crate::store::{due_of, due_string, AppSettings, TodoItem};
use crate::theme::ThemeTokens;
use crate::when::{self, fmt_day, fmt_time, Repeat};
use chrono::{Duration, NaiveDate, NaiveDateTime, NaiveTime};
use serde_json::{json, Value};
use std::collections::HashSet;

/// Adds an item above the done ones. A day or time in it ("pay rent friday", "call bank tomorrow
/// 9am") becomes its due date instead of part of its text; a repeat ("water plants every monday")
/// makes it come back: ticked off, it moves on to its next day. False when it's empty or the list
/// is full.
pub fn add(list: &mut Vec<TodoItem>, text: &str, max: i32, now: NaiveDateTime) -> bool {
    let txt = text.trim();
    if txt.is_empty() || list.len() >= max.max(1) as usize {
        return false;
    }
    let mut item = TodoItem::new(txt.to_string());
    if let Some((title, w)) = when::extract(txt, now) {
        // a repeat starts on a day it happens ("standup weekdays" typed on a Saturday: Monday)
        let date = if w.repeat.occurs_on(w.date, w.date) {
            w.date
        } else {
            w.repeat.next_after(w.date, w.date).unwrap_or(w.date)
        };
        item.text = title;
        item.due = due_string(date, w.time);
        item.repeat = w.repeat.as_str().to_string();
        item.overdue_noted = noted_if_past(&item.due, now);
    }
    let first_done = list.iter().position(|t| t.done).unwrap_or(list.len());
    list.insert(first_done, item);
    true
}

/// How what's typed in the add field will be read: "→ Fri 12 Dec 15:00 · pay rent", "→ Every
/// Monday · water plants", or "" when no day or time is in it.
pub fn read_back(text: &str, now: NaiveDateTime, clock24: bool) -> String {
    match when::extract(text.trim(), now) {
        Some((title, w)) => format!("{} · {}", when::describe(&w, now.date(), clock24), title),
        None => String::new(),
    }
}

/// How often a repeating to-do comes back, for its row ("every week"); None for no repeat.
fn repeat_word(repeat: &str) -> Option<&'static str> {
    Some(match Repeat::from_str(repeat) {
        Repeat::None => return None,
        Repeat::Daily => "every day",
        Repeat::Weekdays => "weekdays",
        Repeat::Weekly => "every week",
        Repeat::Biweekly => "every 2 weeks",
        Repeat::Monthly => "every month",
        Repeat::Yearly => "every year",
    })
}

/// The add field's read-back: how what's typed will be read ("Fri 12 Dec · pay rent"), "" for
/// nothing to say.
#[derive(Default)]
pub struct AddField {
    read: String,
}

impl AddField {
    /// True when it changed.
    pub fn set(&mut self, read: String) -> bool {
        std::mem::replace(&mut self.read, read) != self.read
    }

    pub fn read(&self) -> &str {
        &self.read
    }
}

/// What ticking an item did.
#[derive(Debug, PartialEq)]
pub enum Ticked {
    Nothing,
    /// done, or open again
    Toggled,
    /// a repeating one moved on to its next day (instead of being done): when that is
    MovedOn(String),
}

/// Gives an item a due date: "today", "tomorrow", "nextweek", "" (none), or a typed phrase
/// ("fri 3pm"). False when the phrase doesn't read as a day or time.
pub fn schedule(list: &mut [TodoItem], idx: usize, when_text: &str, now: NaiveDateTime) -> bool {
    let Some(it) = list.get_mut(idx) else { return false };
    let today = now.date();
    let mut repeat = Repeat::None;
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
            Some(w) => {
                repeat = w.repeat;
                due_string(w.date, w.time)
            }
            None => return false,
        },
    };
    it.repeat = repeat.as_str().to_string();
    // a new date: its "overdue" note can come again
    it.overdue_noted = noted_if_past(&due, now);
    it.due = due;
    true
}

/// Whether a due date has passed at `now`: a timed one at its time, a whole day once it's over.
fn is_past(due: &str, now: NaiveDateTime) -> bool {
    due_of(due).is_some_and(|(d, t)| match t {
        Some(t) => d.and_time(t) < now,
        None => d < now.date(),
    })
}

/// A due date that's already past as it's set ("pay rent yesterday") counts as noted today: no
/// "overdue" note for what was just typed (with `daily`, one comes the next morning).
fn noted_if_past(due: &str, now: NaiveDateTime) -> String {
    if is_past(due, now) {
        now.date().format("%Y-%m-%d").to_string()
    } else {
        String::new()
    }
}

/// "Today 15:00", "Tomorrow", "Fri 12 Dec", and whether it's overdue / today.
fn due_label(due: &str, now: NaiveDateTime, clock24: bool) -> (String, &'static str) {
    let Some((d, t)) = due_of(due) else { return (String::new(), "") };
    let today = now.date();
    let label = match t {
        Some(t) => format!("{} {}", fmt_day(d, today), fmt_time(t, clock24)),
        None => fmt_day(d, today),
    };
    let state = if is_past(due, now) {
        "overdue"
    } else if d == today {
        "today"
    } else {
        "later"
    };
    (label, state)
}

/// Ticks an item on or off (open items above done ones, each group in its order). A repeating one
/// ticked off moves on to its next day instead, and stays open: after its due day, or after today
/// when it was overdue (the time of day stays).
pub fn toggle(list: &mut [TodoItem], idx: usize, now: NaiveDateTime, clock24: bool) -> Ticked {
    let Some(it) = list.get_mut(idx) else { return Ticked::Nothing };
    let repeat = Repeat::from_str(&it.repeat);
    if !it.done && repeat != Repeat::None {
        if let Some((due, time)) = due_of(&it.due) {
            if let Some(next) = repeat.next_after(due, due.max(now.date())) {
                it.due = due_string(next, time);
                it.overdue_noted.clear();
                let when = match time {
                    Some(t) => format!("{} {}", fmt_day(next, now.date()), fmt_time(t, clock24)),
                    None => fmt_day(next, now.date()),
                };
                return Ticked::MovedOn(when);
            }
        }
    }
    it.done = !it.done;
    list.sort_by_key(|t| t.done);
    Ticked::Toggled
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

// ---- overdue -------------------------------------------------------------------------------------

/// `todo_overdue`: no note · one note per due date · one each morning while it's open
pub const OVERDUE_OFF: i32 = 0;
pub const OVERDUE_ONCE: i32 = 1;
pub const OVERDUE_DAILY: i32 = 2;

/// How long a timed to-do's "overdue" note waits after its time: its due-time reminder can still
/// show up to 15 minutes late (calendar::due_reminders), and the two shouldn't land together.
const OVERDUE_GRACE_MINS: i64 = 15;

/// The hour of the morning overdue notes go out: the whole-day reminders' hour, else 9:00.
pub fn overdue_morning(day_reminder_hour: i32) -> NaiveTime {
    let h = if (0..24).contains(&day_reminder_hour) { day_reminder_hour as u32 } else { 9 };
    NaiveTime::from_hms_opt(h, 0, 0).unwrap_or(NaiveTime::MIN)
}

/// Open to-dos whose "overdue" note is due at `now`. The first once it has run past its date (a
/// timed one 15 minutes after its time, a whole-day one at `morning` the day after); with
/// `OVERDUE_DAILY`, another each morning after that while it stays open.
pub fn overdue_notes_due(list: &[TodoItem], now: NaiveDateTime, mode: i32, morning: NaiveTime) -> Vec<usize> {
    if mode <= OVERDUE_OFF {
        return Vec::new();
    }
    let mut out = Vec::new();
    for (i, t) in list.iter().enumerate() {
        if t.done {
            continue;
        }
        let Some((d, time)) = due_of(&t.due) else { continue };
        let first = match time {
            Some(tm) => d.and_time(tm) + Duration::minutes(OVERDUE_GRACE_MINS),
            None => (d + Duration::days(1)).and_time(morning),
        };
        if now < first {
            continue;
        }
        let due_now = match NaiveDate::parse_from_str(&t.overdue_noted, "%Y-%m-%d") {
            Err(_) => true,
            Ok(_) if mode == OVERDUE_ONCE => false,
            Ok(last) => last < now.date() && now.time() >= morning,
        };
        if due_now {
            out.push(i);
        }
    }
    out
}

/// Remembers that `idxs` had their note today.
pub fn mark_overdue_noted(list: &mut [TodoItem], idxs: &[usize], today: NaiveDate) {
    let day = today.format("%Y-%m-%d").to_string();
    for &i in idxs {
        if let Some(t) = list.get_mut(i) {
            t.overdue_noted = day.clone();
        }
    }
}

/// One note about overdue to-dos (several at once make one note, not a stack of them).
#[derive(Debug, PartialEq)]
pub struct OverdueNote {
    /// one to-do: its own (a newer note for it replaces this one on the island)
    pub key: String,
    pub title: String,
    pub body: String,
}

/// "Overdue · was due yesterday" for one, "pay rent, call bank + 2 more" for several.
pub fn overdue_note(list: &[TodoItem], idxs: &[usize], now: NaiveDateTime, clock24: bool) -> Option<OverdueNote> {
    let items: Vec<&TodoItem> = idxs.iter().filter_map(|&i| list.get(i)).collect();
    match items.as_slice() {
        [] => None,
        [t] => {
            let today = now.date();
            let when = match due_of(&t.due) {
                Some((d, Some(tm))) if d == today => format!("at {}", fmt_time(tm, clock24)),
                Some((d, tm)) => {
                    let day = if d == today - Duration::days(1) { "yesterday".to_string() } else { fmt_day(d, today) };
                    match tm {
                        Some(tm) => format!("{} {}", day, fmt_time(tm, clock24)),
                        None => day,
                    }
                }
                None => String::new(),
            };
            Some(OverdueNote {
                key: format!("overdue:t{}", t.created),
                title: t.text.clone(),
                body: format!("Overdue · was due {}", when),
            })
        }
        many => {
            let shown = if many.len() > 3 { 2 } else { many.len() };
            let mut body = many[..shown].iter().map(|t| t.text.as_str()).collect::<Vec<_>>().join(", ");
            if many.len() > shown {
                body += &format!(" + {} more", many.len() - shown);
            }
            Some(OverdueNote { key: "overdue".to_string(), title: format!("{} to-dos overdue", many.len()), body })
        }
    }
}

/// The note on the island (red, like an overdue to-do on the page); clicking it opens the list.
pub fn overdue_toast(note: &OverdueNote, s: &AppSettings, red: String) -> ToastEvent {
    ToastEvent::system(note.key.clone(), PRI_SYSTEM, (s.system_ms.max(1500) as u64 * 2).max(6000))
        .queueable()
        .glyph("\u{E9D5}")
        .accent(red)
        .title(note.title.clone())
        .subtitle(note.body.clone())
        .on_click(ToastAction::OpenPage("todo"))
}

/// The To-do slice.
/// `typed`: how the add field reads what's typed in it ("" for nothing to say).
pub fn slice(list: &[TodoItem], s: &AppSettings, now: NaiveDateTime, typed: &str) -> Value {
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
            let (mut due, due_state) = due_label(&it.due, now, s.clock_24h);
            // a repeating one also says how often ("Mon 14 Dec · every week")
            if let (Some(r), false) = (repeat_word(&it.repeat), due.is_empty()) {
                due = format!("{} · {}", due, r);
            }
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
        "typed": typed,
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
        toggle(&mut l, 0, now(), true); // "a" done → goes below "b"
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
        toggle(&mut l, 3, now(), true); // d done: a b c | d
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
        toggle(&mut l, 1, now(), true); // b done: a c d | b
        toggle(&mut l, 0, now(), true); // a done: c d | a b (done ones keep their list order)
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
        // a repeat makes it come back (it used to stay text: a to-do was done once)
        assert_eq!((l[1].text.as_str(), l[1].due.as_str(), l[1].repeat.as_str()), ("water plants", "2026-12-06", "daily"));
        assert!(schedule(&mut l, 1, "tomorrow 3pm", now()));
        assert_eq!(l[1].due, "2026-12-07 15:00");
        assert!(!schedule(&mut l, 1, "whenever", now()));
        assert!(schedule(&mut l, 1, "", now()));
        assert_eq!(l[1].due, "");
        assert!(schedule(&mut l, 0, "today", now()));
        assert_eq!(due_label(&l[0].due, now(), true), ("Today".to_string(), "today"));
        assert_eq!(due_label("2026-12-05", now(), true).1, "overdue");
        let v = slice(&l, &AppSettings::default(), now(), "");
        assert_eq!(v["items"][0]["due"], "Today");
    }

    fn at(day: u32, h: u32, m: u32) -> NaiveDateTime {
        chrono::NaiveDate::from_ymd_opt(2026, 12, day).unwrap().and_hms_opt(h, m, 0).unwrap()
    }

    #[test]
    fn overdue_notes_come_once_or_each_morning() {
        let morning = overdue_morning(9);
        let mut l = vec![TodoItem::new("call bank".into()), TodoItem::new("pay rent".into()), TodoItem::new("no date".into())];
        l[0].due = "2026-12-06 15:00".into();
        l[1].due = "2026-12-06".into();
        // a timed one waits 15 minutes past its time (its reminder's window), a whole-day one for
        // the next morning
        assert!(overdue_notes_due(&l, at(6, 15, 14), OVERDUE_ONCE, morning).is_empty());
        assert_eq!(overdue_notes_due(&l, at(6, 15, 15), OVERDUE_ONCE, morning), [0]);
        mark_overdue_noted(&mut l, &[0], at(6, 15, 15).date());
        assert!(overdue_notes_due(&l, at(7, 8, 59), OVERDUE_ONCE, morning).is_empty());
        assert_eq!(overdue_notes_due(&l, at(7, 9, 0), OVERDUE_ONCE, morning), [1]);
        mark_overdue_noted(&mut l, &[1], at(7, 9, 0).date());
        // once: never again (a PC that was off for days too); daily: each morning after
        assert!(overdue_notes_due(&l, at(20, 10, 0), OVERDUE_ONCE, morning).is_empty());
        // (the timed one had its first note the day before, the whole-day one this morning)
        assert_eq!(overdue_notes_due(&l, at(7, 23, 0), OVERDUE_DAILY, morning), [0]);
        mark_overdue_noted(&mut l, &[0], at(7, 23, 0).date());
        assert!(overdue_notes_due(&l, at(8, 8, 59), OVERDUE_DAILY, morning).is_empty());
        assert_eq!(overdue_notes_due(&l, at(8, 9, 0), OVERDUE_DAILY, morning), [0, 1]);
        assert!(overdue_notes_due(&l, at(8, 9, 0), OVERDUE_OFF, morning).is_empty());
        // done ones never
        l[0].done = true;
        assert_eq!(overdue_notes_due(&l, at(8, 9, 0), OVERDUE_DAILY, morning), [1]);
        // a new date starts over
        assert!(schedule(&mut l, 1, "tomorrow", at(9, 10, 0)));
        assert_eq!((l[1].due.as_str(), l[1].overdue_noted.as_str()), ("2026-12-10", ""));
        assert!(overdue_notes_due(&l, at(10, 23, 0), OVERDUE_ONCE, morning).is_empty());
        assert_eq!(overdue_notes_due(&l, at(11, 9, 0), OVERDUE_ONCE, morning), [1]);
        // a date already past as it's set is no news: no note for it (daily: from the next morning)
        assert!(schedule(&mut l, 1, "today 8am", at(11, 10, 0)));
        assert_eq!(l[1].overdue_noted, "2026-12-11");
        assert!(overdue_notes_due(&l, at(11, 10, 1), OVERDUE_DAILY, morning).is_empty());
        assert_eq!(overdue_notes_due(&l, at(12, 9, 0), OVERDUE_DAILY, morning), [1]);
        // the morning hour falls back to 9:00 when whole-day reminders are off
        assert_eq!(overdue_morning(-1), overdue_morning(9));
        assert_eq!(overdue_morning(7), NaiveTime::from_hms_opt(7, 0, 0).unwrap());
    }

    #[test]
    fn overdue_notes_read_well() {
        let mut l: Vec<TodoItem> = ["call bank", "pay rent", "book dentist", "renew passport", "water plants"]
            .iter()
            .map(|t| TodoItem::new(t.to_string()))
            .collect();
        l[0].due = "2026-12-09 15:00".into();
        l[1].due = "2026-12-08".into();
        l[2].due = "2026-12-08 14:30".into();
        l[3].due = "2026-12-01".into();
        let now = at(9, 16, 0);
        let one = |i: usize| overdue_note(&l, &[i], now, true).unwrap();
        assert_eq!(one(0).body, "Overdue · was due at 15:00");
        assert_eq!(one(1).body, "Overdue · was due yesterday");
        assert_eq!(one(2).body, "Overdue · was due yesterday 14:30");
        assert_eq!(one(3).body, "Overdue · was due Tue 1 Dec");
        assert_eq!((one(0).title.as_str(), one(0).key.as_str()), ("call bank", format!("overdue:t{}", l[0].created).as_str()));
        let two = overdue_note(&l, &[0, 1], now, true).unwrap();
        assert_eq!((two.key.as_str(), two.title.as_str(), two.body.as_str()), ("overdue", "2 to-dos overdue", "call bank, pay rent"));
        assert_eq!(overdue_note(&l, &[0, 1, 2], now, true).unwrap().body, "call bank, pay rent, book dentist");
        assert_eq!(overdue_note(&l, &[0, 1, 2, 3, 4], now, true).unwrap().body, "call bank, pay rent + 3 more");
        assert!(overdue_note(&l, &[], now, true).is_none());
        let toast = overdue_toast(&two, &AppSettings::default(), "#ff453a".into());
        assert!(matches!(toast.click_action, ToastAction::OpenPage("todo")));
        assert!(toast.queueable);
    }

    #[test]
    fn a_repeating_todo_comes_back_when_ticked() {
        // Sunday 6 Dec 2026, 10:00
        let mut l = Vec::new();
        assert!(add(&mut l, "water plants every monday 9am", 50, now()));
        assert_eq!(l[0].text, "water plants");
        assert_eq!(l[0].repeat, "weekly");
        assert_eq!(l[0].due, "2026-12-07 09:00");
        // ticked off: open still, a week on, the time kept
        assert_eq!(toggle(&mut l, 0, now(), true), Ticked::MovedOn("Mon 14 Dec 09:00".into()));
        assert!(!l[0].done);
        assert_eq!(l[0].due, "2026-12-14 09:00");
        // overdue by weeks: on to the next one still to come
        l[0].due = "2026-11-02 09:00".into();
        assert_eq!(toggle(&mut l, 0, now(), true), Ticked::MovedOn("Tomorrow 09:00".into()));
        // its row says how often
        let v = slice(&l, &AppSettings::default(), now(), "");
        assert!(v["items"][0]["due"].as_str().unwrap().ends_with("· every week"));
        // weekdays typed on a weekend start on Monday
        let sat = chrono::NaiveDate::from_ymd_opt(2026, 12, 12).unwrap().and_hms_opt(10, 0, 0).unwrap();
        let mut l = Vec::new();
        add(&mut l, "standup weekdays", 50, sat);
        assert_eq!(l[0].due, "2026-12-14");
        // a plain one is just done
        add(&mut l, "buy milk", 50, now());
        assert_eq!(toggle(&mut l, 1, now(), true), Ticked::Toggled);
        // a new date without a repeat clears it
        let mut l = Vec::new();
        add(&mut l, "gym every monday", 50, now());
        assert!(schedule(&mut l, 0, "tomorrow", now()));
        assert_eq!(l[0].repeat, "");
    }

    #[test]
    fn the_add_field_says_how_it_reads() {
        assert_eq!(read_back("pay rent friday", now(), true), "Fri · pay rent");
        assert_eq!(read_back("water plants every monday", now(), true), "Every Monday · water plants");
        assert_eq!(read_back("buy milk", now(), true), "");
    }
}
