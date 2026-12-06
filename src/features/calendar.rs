//! The calendar: what's on each day (the schedule's own entries and to-dos with a due date), the
//! month the Calendar page shows, reminders, and Home's card for what's coming up.
//!
//! Owns the month on screen and the selected day. The entries live in the store (schedule.json,
//! todos.json); the functions here read them, and add / change / remove schedule entries.

use crate::features::toasts::{ToastAction, ToastEvent, PRI_SYSTEM};
use crate::store::{due_of, AppSettings, ScheduleFile, ScheduleItem, TodoItem};
use crate::theme::ThemeTokens;
use crate::when::{self, fmt_day, fmt_time, month_short, Repeat};
use chrono::{Datelike, Duration, NaiveDate, NaiveDateTime, NaiveTime};
use serde_json::{json, Value};

/// One thing on a day.
#[derive(Clone, Debug, PartialEq)]
pub struct Entry {
    /// "event" (the schedule's own) | "todo"
    pub kind: &'static str,
    /// stable per day (a repeating entry has one per day it happens)
    pub key: String,
    /// the schedule entry's id ("" for a to-do)
    pub id: String,
    /// the to-do's place in the list (to-dos only)
    pub idx: usize,
    pub title: String,
    pub date: NaiveDate,
    pub time: Option<NaiveTime>,
    pub repeat: Repeat,
    pub done: bool,
    /// a to-do from an earlier day that isn't done (listed on today)
    pub overdue: bool,
}

impl Entry {
    pub fn start(&self) -> NaiveDateTime {
        self.date.and_time(self.time.unwrap_or(NaiveTime::MIN))
    }
}

/// Everything on `day`: the whole-day ones first, then by time. On `today`, open to-dos whose day
/// has passed come along (overdue).
pub fn entries_on(day: NaiveDate, today: NaiveDate, sched: &ScheduleFile, todos: &[TodoItem]) -> Vec<Entry> {
    let mut out = Vec::new();
    for it in &sched.items {
        let Some(start) = it.start() else { continue };
        let rep = it.repeats();
        if rep.occurs_on(start, day) {
            out.push(Entry {
                kind: "event",
                key: format!("{}@{}", it.id, day.format("%Y-%m-%d")),
                id: it.id.clone(),
                idx: 0,
                title: it.title.clone(),
                date: day,
                time: it.clock(),
                repeat: rep,
                done: false,
                overdue: false,
            });
        }
    }
    for (idx, t) in todos.iter().enumerate() {
        let Some((d, time)) = due_of(&t.due) else { continue };
        let overdue = day == today && d < today && !t.done;
        if d == day || overdue {
            out.push(Entry {
                kind: "todo",
                key: format!("t{}", t.created),
                id: String::new(),
                idx,
                title: t.text.clone(),
                date: d,
                time: if overdue { None } else { time },
                repeat: Repeat::None,
                done: t.done,
                overdue,
            });
        }
    }
    out.sort_by_key(|e| (!e.overdue, e.time.is_some(), e.time));
    out
}

/// What's next after `now`, up to `days` ahead (timed entries not yet started, then whole days).
pub fn upcoming(now: NaiveDateTime, days: i64, sched: &ScheduleFile, todos: &[TodoItem]) -> Vec<Entry> {
    let today = now.date();
    let mut out = Vec::new();
    for k in 0..=days {
        let day = today + Duration::days(k);
        for e in entries_on(day, today, sched, todos) {
            if e.done || e.overdue {
                continue;
            }
            if k == 0 && e.time.is_some_and(|t| day.and_time(t) <= now) {
                continue;
            }
            out.push(e);
        }
    }
    out
}

/// Adds an entry from what was typed ("lunch 12:30", "gym every monday 7am"). A typed day wins;
/// otherwise it goes on `day` (the day picked on the page). False when there's no title.
pub fn add_typed(sched: &mut ScheduleFile, text: &str, day: NaiveDate, now: NaiveDateTime) -> Option<ScheduleItem> {
    let (title, w) = typed(text, day, now)?;
    let item = ScheduleItem::new(&title, &w);
    sched.items.push(item.clone());
    Some(item)
}

/// Reads typed text into a title and a moment on `day` (or the day the text names).
fn typed(text: &str, day: NaiveDate, now: NaiveDateTime) -> Option<(String, when::When)> {
    let text = text.trim();
    if text.is_empty() {
        return None;
    }
    // only a day or time, nothing to call it
    if when::parse(text, now).is_some() {
        return None;
    }
    match when::extract(text, now) {
        Some((title, mut w)) => {
            if !w.dated {
                w.date = day;
            }
            Some((title, w))
        }
        None => Some((text.to_string(), when::When { date: day, time: None, repeat: Repeat::None, dated: false })),
    }
}

/// New text for an entry (read like `add_typed`, its own day kept unless the text names another);
/// empty text removes it.
pub fn edit_typed(sched: &mut ScheduleFile, id: &str, text: &str, now: NaiveDateTime) -> bool {
    let Some(pos) = sched.items.iter().position(|i| i.id == id) else { return false };
    if text.trim().is_empty() {
        sched.items.remove(pos);
        return true;
    }
    let day = sched.items[pos].start().unwrap_or(now.date());
    let Some((title, w)) = typed(text, day, now) else { return false };
    let it = &mut sched.items[pos];
    it.title = title;
    it.set_when(&w);
    true
}

pub fn delete(sched: &mut ScheduleFile, id: &str) -> bool {
    let before = sched.items.len();
    sched.items.retain(|i| i.id != id);
    sched.items.len() != before
}

/// An entry as it's edited: its title, time and repeat in words, so it reads back the same.
fn edit_text(it: &ScheduleItem) -> String {
    let mut s = it.title.clone();
    if let Some(t) = it.clock() {
        s.push(' ');
        s.push_str(&t.format("%H:%M").to_string());
    }
    if !it.repeat.is_empty() {
        s.push(' ');
        s.push_str(&it.repeat);
    }
    s
}

// ---- reminders -----------------------------------------------------------------------------------

/// A reminder that's due now.
#[derive(Clone, Debug)]
pub struct Reminder {
    /// what it's remembered as (once shown, never again)
    pub key: String,
    pub entry: Entry,
}

/// Reminders due at `now`: a timed entry `remind_before` minutes ahead (up to 15 minutes after it
/// started, for a PC that was off), a whole-day entry or a dated to-do at the morning hour of its
/// day. None that were shown already, none for done to-dos.
pub fn due_reminders(now: NaiveDateTime, sched: &ScheduleFile, todos: &[TodoItem], s: &AppSettings) -> Vec<Reminder> {
    if !s.cal_reminders {
        return Vec::new();
    }
    let today = now.date();
    let lead = Duration::minutes(s.cal_remind_before.clamp(0, 24 * 60) as i64);
    let mut out = Vec::new();
    // tomorrow too: a reminder ahead of something just after midnight
    for day in [today, today + Duration::days(1)] {
        for e in entries_on(day, today, sched, todos) {
            if e.done || e.overdue {
                continue;
            }
            let due = match e.time {
                Some(t) => {
                    let start = day.and_time(t);
                    now >= start - lead && now <= start + Duration::minutes(15)
                }
                None => {
                    let hour = s.cal_day_reminder_hour;
                    day == today
                        && (0..24).contains(&hour)
                        && now.time() >= NaiveTime::from_hms_opt(hour as u32, 0, 0).unwrap_or(NaiveTime::MIN)
                }
            };
            if !due {
                continue;
            }
            let key = format!("{}@{}", e.key.split('@').next().unwrap_or(&e.key), e.start().format("%Y-%m-%d %H:%M"));
            if sched.reminded.contains(&key) {
                continue;
            }
            out.push(Reminder { key, entry: e });
        }
    }
    out
}

/// Remembers reminders as shown, and forgets ones older than a few days.
pub fn mark_reminded(sched: &mut ScheduleFile, keys: &[String], today: NaiveDate) {
    for k in keys {
        if !sched.reminded.contains(k) {
            sched.reminded.push(k.clone());
        }
    }
    let oldest = today - Duration::days(3);
    sched.reminded.retain(|k| {
        k.rsplit('@')
            .next()
            .and_then(|at| NaiveDate::parse_from_str(at.get(..10).unwrap_or(""), "%Y-%m-%d").ok())
            .is_some_and(|d| d >= oldest)
    });
}

/// "In 10 min · 15:00", "Now · 15:00", "Started 5 min ago", "Today", "Due today"
fn lead_text(e: &Entry, now: NaiveDateTime, clock24: bool) -> String {
    match e.time {
        Some(t) => {
            let mins = (e.date.and_time(t) - now).num_minutes();
            let when = fmt_time(t, clock24);
            if mins > 60 {
                format!("{} · {}", fmt_day(e.date, now.date()), when)
            } else if mins >= 1 {
                format!("In {} min · {}", mins, when)
            } else if mins >= -1 {
                format!("Now · {}", when)
            } else {
                format!("Started {} min ago · {}", -mins, when)
            }
        }
        None if e.kind == "todo" => "Due today".to_string(),
        None => "Today".to_string(),
    }
}

/// The note a reminder shows on the island (clicking it opens the Calendar page).
pub fn reminder_toast(r: &Reminder, now: NaiveDateTime, s: &AppSettings, accent: String) -> ToastEvent {
    let kind = if r.entry.kind == "todo" { "To-do" } else { "Calendar" };
    ToastEvent::system(format!("reminder:{}", r.key), PRI_SYSTEM, (s.system_ms.max(1500) as u64 * 2).max(6000))
        .queueable()
        .glyph(if r.entry.kind == "todo" { "\u{E9D5}" } else { "\u{E787}" })
        .accent(accent)
        .title(r.entry.title.clone())
        .subtitle(format!("{} · {}", kind, lead_text(&r.entry, now, s.clock_24h)))
        .on_click(ToastAction::OpenPage("calendar"))
}

// ---- the page ------------------------------------------------------------------------------------

pub struct Calendar {
    /// the first day of the month on screen
    month: NaiveDate,
    selected: NaiveDate,
    /// the day it was when the selection was last moved (a new day moves a selection on today along)
    today: NaiveDate,
    /// what's being typed in the page's add field, read back as a preview ("→ Tomorrow 3:00 PM")
    preview: String,
}

/// The first day of the week holding `d` (Monday, or Sunday with `sunday_first`).
fn week_start(d: NaiveDate, sunday_first: bool) -> NaiveDate {
    let back = if sunday_first { d.weekday().num_days_from_sunday() } else { d.weekday().num_days_from_monday() };
    d - Duration::days(back as i64)
}

fn first_of_month(d: NaiveDate) -> NaiveDate {
    NaiveDate::from_ymd_opt(d.year(), d.month(), 1).unwrap_or(d)
}

impl Calendar {
    pub fn new(today: NaiveDate) -> Self {
        Self { month: first_of_month(today), selected: today, today, preview: String::new() }
    }

    /// ‹ / ›: a week in the week view (the selection moves with it), a month in the month view.
    pub fn step(&mut self, delta: i32, month_view: bool) {
        if month_view {
            self.step_month(delta);
        } else {
            self.select(self.selected + Duration::days(7 * delta as i64));
        }
    }

    /// The add field's text changed (its preview follows). False when it's the same.
    pub fn set_preview(&mut self, text: &str) -> bool {
        if self.preview == text {
            return false;
        }
        self.preview = text.to_string();
        true
    }

    pub fn selected(&self) -> NaiveDate {
        self.selected
    }

    /// Picks a day (the month follows it).
    pub fn select(&mut self, day: NaiveDate) {
        self.selected = day;
        self.month = first_of_month(day);
    }

    /// The month before / after (the selection stays where it was).
    pub fn step_month(&mut self, delta: i32) {
        let total = self.month.year() * 12 + self.month.month0() as i32 + delta;
        if let Some(m) = NaiveDate::from_ymd_opt(total.div_euclid(12), total.rem_euclid(12) as u32 + 1, 1) {
            self.month = m;
        }
    }

    /// Back to today (the island opened again, the Today button).
    pub fn go_today(&mut self, today: NaiveDate) {
        self.today = today;
        self.select(today);
    }

    /// The day changed (midnight): true when the page must be redrawn. A selection on the old
    /// today moves to the new one.
    pub fn roll_day(&mut self, today: NaiveDate) -> bool {
        if today == self.today {
            return false;
        }
        if self.selected == self.today {
            self.select(today);
        }
        self.today = today;
        true
    }

    /// The Calendar slice.
    pub fn slice(&self, sched: &ScheduleFile, todos: &[TodoItem], s: &AppSettings, now: NaiveDateTime) -> Value {
        let today = now.date();
        let sunday_first = s.cal_week_start == 1;
        // the grid: six weeks from the week holding the 1st
        let lead = if sunday_first {
            self.month.weekday().num_days_from_sunday()
        } else {
            self.month.weekday().num_days_from_monday()
        } as i64;
        let first_cell = self.month - Duration::days(lead);
        let cells: Vec<Value> = (0..42)
            .map(|k| {
                let day = first_cell + Duration::days(k);
                let on = entries_on(day, today, sched, todos);
                let open = on.iter().filter(|e| !e.done && !e.overdue).count();
                json!({
                    "date": day.format("%Y-%m-%d").to_string(),
                    "day": day.day(),
                    "inMonth": day.month() == self.month.month(),
                    "today": day == today,
                    "selected": day == self.selected,
                    "weekend": day.weekday().num_days_from_monday() >= 5,
                    "count": open,
                })
            })
            .collect();
        let weekdays: Vec<&str> = if sunday_first {
            vec!["S", "M", "T", "W", "T", "F", "S"]
        } else {
            vec!["M", "T", "W", "T", "F", "S", "S"]
        };
        // the week view's strip: the week holding the selected day
        let wk = week_start(self.selected, sunday_first);
        let week: Vec<Value> = (0..7)
            .map(|k| {
                let day = wk + Duration::days(k);
                let open = entries_on(day, today, sched, todos).iter().filter(|e| !e.done && !e.overdue).count();
                json!({
                    "date": day.format("%Y-%m-%d").to_string(),
                    "day": day.day(),
                    "weekday": day.format("%a").to_string(),
                    "today": day == today,
                    "selected": day == self.selected,
                    "weekend": day.weekday().num_days_from_monday() >= 5,
                    "count": open,
                })
            })
            .collect();

        let entries = entries_on(self.selected, today, sched, todos);
        // Today: where the "now" line goes in the list (before the first entry still to come; after
        // the last when all have started). Not on other days, nor without entries that have a time.
        let now_at: i64 = if self.selected == today && entries.iter().any(|e| e.time.is_some() && !e.overdue) {
            entries
                .iter()
                .position(|e| !e.overdue && e.time.is_some_and(|t| today.and_time(t) > now))
                .unwrap_or(entries.len()) as i64
        } else {
            -1
        };
        let agenda: Vec<Value> = entries
            .iter()
            .map(|e| {
                let past = e.time.is_some_and(|t| e.date.and_time(t) < now) || (e.time.is_none() && e.date < today && !e.overdue);
                let sub = if e.overdue {
                    format!("Overdue · was due {}", fmt_day(e.date, today))
                } else {
                    match e.repeat {
                        Repeat::None if e.kind == "todo" => "To-do".to_string(),
                        Repeat::None => String::new(),
                        r => when::describe(&when::When { date: e.date, time: None, repeat: r, dated: true }, today, s.clock_24h),
                    }
                };
                let edit = sched.items.iter().find(|i| i.id == e.id).map(edit_text).unwrap_or_default();
                json!({
                    "key": e.key,
                    "kind": e.kind,
                    "id": e.id,
                    "idx": e.idx,
                    "title": e.title,
                    "time": e.time.map(|t| fmt_time(t, s.clock_24h)).unwrap_or_default(),
                    "allDay": e.time.is_none(),
                    "sub": sub,
                    "done": e.done,
                    "overdue": e.overdue,
                    "past": past,
                    "editText": edit,
                })
            })
            .collect();

        // what's next, for an empty day
        let next = upcoming(now, 30, sched, todos)
            .into_iter()
            .find(|e| e.date > self.selected)
            .map(|e| {
                let when = match e.time {
                    Some(t) => format!("{} {}", fmt_day(e.date, today), fmt_time(t, s.clock_24h)),
                    None => fmt_day(e.date, today),
                };
                json!({ "title": e.title, "when": when, "date": e.date.format("%Y-%m-%d").to_string() })
            })
            .unwrap_or(Value::Null);

        let sel_label = {
            let d = self.selected;
            let rel = match (d - today).num_days() {
                0 => "Today · ",
                1 => "Tomorrow · ",
                -1 => "Yesterday · ",
                _ => "",
            };
            format!("{}{} {} {}", rel, d.format("%A"), d.day(), month_short(d.month()))
        };

        // the add field read back: what it would add, and when
        let preview = if self.preview.trim().is_empty() {
            Value::Null
        } else if when::parse(self.preview.trim(), now).is_some() {
            json!({ "title": "", "when": "Add a name too, e.g. Lunch" })
        } else {
            match typed(&self.preview, self.selected, now) {
                Some((title, w)) => {
                    let mut when = when::describe(&w, today, s.clock_24h);
                    if w.time.is_none() && w.repeat == Repeat::None {
                        when.push_str(" · all day");
                    }
                    json!({ "title": title, "when": when })
                }
                None => Value::Null,
            }
        };

        let month_view = s.cal_view == 1;
        // the header names the month on screen: the grid's in the month view, the picked day's in
        // the week view
        let label_month = if month_view { self.month } else { first_of_month(self.selected) };

        json!({
            "view": if month_view { "month" } else { "week" },
            "monthLabel": format!("{} {}", label_month.format("%B"), label_month.year()),
            // months counted from year 0, so QML can tell which way a change went (slide direction)
            "monthSeq": label_month.year() * 12 + label_month.month0() as i32,
            "week": week,
            "weekSeq": (wk - NaiveDate::from_ymd_opt(2000, 1, 3).unwrap_or(wk)).num_days() / 7,
            "nowAt": now_at,
            "nowLabel": fmt_time(now.time(), s.clock_24h),
            "preview": preview,
            "weekdays": weekdays,
            "cells": cells,
            "selected": self.selected.format("%Y-%m-%d").to_string(),
            "selectedLabel": sel_label,
            "isToday": self.selected == today,
            "showingThisMonth": self.month == first_of_month(today),
            "agenda": agenda,
            "next": next,
        })
    }
}

/// Home's card for the calendar: the next entry today with a time (not done, not more than 15
/// minutes under way), and whether it's soon (within the hour: it then comes before the song).
/// A soon one fills a bar as it gets closer; a later one says how long until it.
pub fn now_card(now: NaiveDateTime, sched: &ScheduleFile, todos: &[TodoItem], s: &AppSettings, t: &ThemeTokens) -> Option<(Value, bool)> {
    let today = now.date();
    let e = entries_on(today, today, sched, todos).into_iter().find(|e| {
        !e.done && e.time.is_some_and(|tm| today.and_time(tm) > now - Duration::minutes(15))
    })?;
    let start = today.and_time(e.time?);
    let mins = (start - now).num_minutes();
    let soon = mins <= 60;
    let sub = if soon {
        lead_text(&e, now, s.clock_24h)
    } else {
        let h = mins / 60;
        let m = mins % 60;
        let wait = if m == 0 { format!("in {} h", h) } else { format!("in {} h {} min", h, m) };
        format!("Next today · {} · {}", fmt_time(e.time?, s.clock_24h), wait)
    };
    Some((
        json!({
            "kind": "event",
            "page": "calendar",
            "glyph": "\u{E787}",
            "title": e.title,
            "sub": sub,
            // the last hour before it fills the bar
            "progress": if soon { (1.0 - mins.max(0) as f64 / 60.0).clamp(0.0, 1.0) } else { 0.0 },
            "showProgress": soon,
            "artUrl": "",
            "barColor": t.accent.to_qml(),
            "quickAction": "",
            "quickGlyph": "chevron-right",
        }),
        soon,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::store::due_string;

    fn d(m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(2026, m, day).unwrap()
    }
    fn at(m: u32, day: u32, h: u32, min: u32) -> NaiveDateTime {
        d(m, day).and_hms_opt(h, min, 0).unwrap()
    }

    #[test]
    fn typed_entries_land_on_the_right_day() {
        let mut s = ScheduleFile::default();
        let now = at(12, 6, 22, 0);
        // a time alone goes on the picked day
        let it = add_typed(&mut s, "lunch 12:30", d(12, 9), now).unwrap();
        assert_eq!((it.date.as_str(), it.time.as_str()), ("2026-12-09", "12:30"));
        // a typed day wins
        let it = add_typed(&mut s, "dentist tomorrow 3pm", d(12, 9), now).unwrap();
        assert_eq!((it.date.as_str(), it.time.as_str()), ("2026-12-07", "15:00"));
        // no phrase: the whole day
        let it = add_typed(&mut s, "Mom's birthday", d(12, 20), now).unwrap();
        assert_eq!((it.date.as_str(), it.time.as_str(), it.title.as_str()), ("2026-12-20", "", "Mom's birthday"));
        assert!(add_typed(&mut s, "   ", d(12, 9), now).is_none());
        assert!(add_typed(&mut s, "tomorrow 3pm", d(12, 9), now).is_none());

        let gym = add_typed(&mut s, "gym every monday 7am", d(12, 9), now).unwrap();
        assert_eq!(gym.repeat, "weekly");
        let mondays: Vec<bool> = [7, 14, 15].iter().map(|day| !entries_on(d(12, *day), d(12, 6), &s, &[]).iter().all(|e| e.id != gym.id)).collect();
        assert_eq!(mondays, [true, true, false]);

        // edited: its own day kept, the time changed
        assert!(edit_typed(&mut s, &gym.id, "gym 18:00 weekly", now));
        let g = s.items.iter().find(|i| i.id == gym.id).unwrap();
        assert_eq!((g.date.as_str(), g.time.as_str(), g.repeat.as_str()), ("2026-12-07", "18:00", "weekly"));
        assert_eq!(edit_text(g), "gym 18:00 weekly");
        assert!(edit_typed(&mut s, &gym.id, "", now));
        assert!(!s.items.iter().any(|i| i.id == gym.id));
    }

    #[test]
    fn days_list_whole_day_first_and_overdue_todos_on_today() {
        let mut s = ScheduleFile::default();
        let now = at(12, 6, 9, 0);
        add_typed(&mut s, "standup 9:30", d(12, 6), now);
        add_typed(&mut s, "holiday", d(12, 6), now);
        let mut todo = TodoItem::new("pay rent".into());
        todo.due = due_string(d(12, 4), None);
        let mut later = TodoItem::new("call bank".into());
        later.due = due_string(d(12, 6), NaiveTime::from_hms_opt(8, 0, 0));
        let todos = vec![todo, later];
        let on = entries_on(d(12, 6), d(12, 6), &s, &todos);
        let titles: Vec<&str> = on.iter().map(|e| e.title.as_str()).collect();
        assert_eq!(titles, ["pay rent", "holiday", "call bank", "standup"]);
        assert!(on[0].overdue);
        // not overdue on any other day
        assert!(entries_on(d(12, 7), d(12, 6), &s, &todos).iter().all(|e| !e.overdue));
    }

    #[test]
    fn reminders_come_once_ahead_of_time() {
        let mut s = ScheduleFile::default();
        let mut set = AppSettings::default();
        set.cal_remind_before = 10;
        set.cal_day_reminder_hour = 9;
        let made = at(12, 6, 8, 0);
        add_typed(&mut s, "standup 9:30", d(12, 6), made);
        add_typed(&mut s, "holiday", d(12, 6), made);
        assert!(due_reminders(at(12, 6, 8, 30), &s, &[], &set).is_empty());
        let r = due_reminders(at(12, 6, 9, 0), &s, &[], &set);
        assert_eq!(r.iter().map(|r| r.entry.title.as_str()).collect::<Vec<_>>(), ["holiday"]);
        let r = due_reminders(at(12, 6, 9, 21), &s, &[], &set);
        assert_eq!(r.len(), 2);
        let keys: Vec<String> = r.iter().map(|r| r.key.clone()).collect();
        mark_reminded(&mut s, &keys, d(12, 6));
        assert!(due_reminders(at(12, 6, 9, 25), &s, &[], &set).is_empty());
        // long after the start: no late reminder
        let mut fresh = ScheduleFile::default();
        add_typed(&mut fresh, "standup 9:30", d(12, 6), made);
        assert!(due_reminders(at(12, 6, 10, 0), &fresh, &[], &set).is_empty());
        let toast = reminder_toast(&due_reminders(at(12, 6, 9, 22), &fresh, &[], &set)[0], at(12, 6, 9, 22), &set, String::new());
        assert_eq!(toast.subtitle, "Calendar · In 8 min · 09:30");
        // old reminded keys are forgotten
        mark_reminded(&mut s, &[], d(12, 20));
        assert!(s.reminded.is_empty());
    }

    #[test]
    fn the_week_view_now_line_and_preview() {
        let mut s = ScheduleFile::default();
        let set = AppSettings::default();
        let made = at(12, 6, 8, 0);
        add_typed(&mut s, "standup 9:30", d(12, 6), made);
        add_typed(&mut s, "lunch 12:30", d(12, 6), made);
        add_typed(&mut s, "holiday", d(12, 6), made);
        let mut c = Calendar::new(d(12, 6));
        // 10:00: the line goes between standup (started) and lunch (to come), after the whole day
        let v = c.slice(&s, &[], &set, at(12, 6, 10, 0));
        assert_eq!(v["view"], "week");
        let week = v["week"].as_array().unwrap();
        assert_eq!(week.len(), 7);
        // Monday first: Sun 6 Dec is the last day of the week of Mon 30 Nov
        assert_eq!(week[0]["date"], "2026-11-30");
        assert_eq!(week[6]["selected"], true);
        let titles: Vec<&str> = v["agenda"].as_array().unwrap().iter().map(|a| a["title"].as_str().unwrap()).collect();
        assert_eq!(titles, ["holiday", "standup", "lunch"]);
        assert_eq!(v["nowAt"], 2);
        // after everything: at the end; another day: none
        assert_eq!(c.slice(&s, &[], &set, at(12, 6, 13, 0))["nowAt"], 3);
        c.step(1, false);
        assert_eq!(c.selected(), d(12, 13), "a week on");
        assert_eq!(c.slice(&s, &[], &set, at(12, 6, 10, 0))["nowAt"], -1);
        c.step(-1, false);

        // the add field read back
        assert!(c.set_preview("dentist tomorrow 3pm"));
        assert!(!c.set_preview("dentist tomorrow 3pm"));
        let p = &c.slice(&s, &[], &set, at(12, 6, 10, 0))["preview"];
        assert_eq!(p["title"], "dentist");
        assert!(p["when"].as_str().unwrap().starts_with("Tomorrow"), "{p}");
        c.set_preview("Mom's birthday");
        assert_eq!(c.slice(&s, &[], &set, at(12, 6, 10, 0))["preview"]["when"], "Today · all day");
        c.set_preview("3pm");
        assert_eq!(c.slice(&s, &[], &set, at(12, 6, 10, 0))["preview"]["title"], "");
        c.set_preview("");
        assert!(c.slice(&s, &[], &set, at(12, 6, 10, 0))["preview"].is_null());
    }

    #[test]
    fn homes_card_soon_and_later() {
        let mut s = ScheduleFile::default();
        let set = AppSettings::default();
        let t = crate::features::theme::tokens(&set, crate::theme::Color::default());
        add_typed(&mut s, "lunch 12:30", d(12, 6), at(12, 6, 8, 0));
        // three hours ahead: later today, no bar
        let (card, soon) = now_card(at(12, 6, 9, 30), &s, &[], &set, &t).unwrap();
        assert!(!soon);
        assert_eq!(card["showProgress"], false);
        assert!(card["sub"].as_str().unwrap().contains("in 3 h"), "{card}");
        // 15 minutes ahead: soon, the bar three quarters full
        let (card, soon) = now_card(at(12, 6, 12, 15), &s, &[], &set, &t).unwrap();
        assert!(soon);
        assert_eq!(card["progress"], 0.75);
        // long started: nothing
        assert!(now_card(at(12, 6, 13, 0), &s, &[], &set, &t).is_none());
    }

    #[test]
    fn the_month_grid() {
        let s = ScheduleFile::default();
        // the month view: the header follows the grid's month
        let mut set = AppSettings::default();
        set.cal_view = 1;
        let mut c = Calendar::new(d(12, 6));
        let v = c.slice(&s, &[], &set, at(12, 6, 10, 0));
        assert_eq!(v["monthLabel"], "December 2026");
        let cells = v["cells"].as_array().unwrap();
        assert_eq!(cells.len(), 42);
        // Monday first: 1 Dec 2026 is a Tuesday, so the grid starts on Mon 30 Nov
        assert_eq!(cells[0]["date"], "2026-11-30");
        assert_eq!(cells[0]["inMonth"], false);
        c.step_month(1);
        let v = c.slice(&s, &[], &set, at(12, 6, 10, 0));
        assert_eq!(v["monthLabel"], "January 2027");
        assert_eq!(v["selected"], "2026-12-06");
        c.step_month(-13);
        assert_eq!(c.slice(&s, &[], &set, at(12, 6, 10, 0))["monthLabel"], "December 2025");
        assert!(c.roll_day(d(12, 7)));
        assert_eq!(c.selected(), d(12, 7));
    }
}
