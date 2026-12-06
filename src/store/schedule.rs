//! The schedule (schedule.json): things on the calendar, made in the launcher (`schedule …`) or on
//! the Calendar page. Dates and times are local and stored as written ("2026-12-07", "15:00"), so
//! an item stays at 15:00 wherever the PC's clock says it is.

use super::*;
use crate::when::{Repeat, When};
use chrono::{NaiveDate, NaiveTime};

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ScheduleItem {
    /// stable id ("e" + creation ticks)
    #[serde(rename = "Id", deserialize_with = "null_default")]
    pub id: String,
    #[serde(rename = "Title", deserialize_with = "null_default")]
    pub title: String,
    /// "2026-12-07" (the first day, for a repeating item)
    #[serde(rename = "Date", deserialize_with = "null_default")]
    pub date: String,
    /// "15:00", or "" for the whole day
    #[serde(rename = "Time", deserialize_with = "null_default")]
    pub time: String,
    /// "" | "daily" | "weekdays" | "weekly" | "monthly" | "yearly"
    #[serde(rename = "Repeat", deserialize_with = "null_default")]
    pub repeat: String,
    #[serde(rename = "Created")]
    pub created: i64,
}

impl ScheduleItem {
    pub fn new(title: &str, w: &When) -> Self {
        let created = dotnet_now_ticks();
        Self {
            id: format!("e{}", created),
            title: title.trim().to_string(),
            date: w.date.format("%Y-%m-%d").to_string(),
            time: w.time.map(|t| t.format("%H:%M").to_string()).unwrap_or_default(),
            repeat: w.repeat.as_str().to_string(),
            created,
        }
    }

    pub fn start(&self) -> Option<NaiveDate> {
        NaiveDate::parse_from_str(&self.date, "%Y-%m-%d").ok()
    }

    pub fn clock(&self) -> Option<NaiveTime> {
        NaiveTime::parse_from_str(&self.time, "%H:%M").ok()
    }

    pub fn repeats(&self) -> Repeat {
        Repeat::from_str(&self.repeat)
    }

    pub fn when(&self) -> Option<When> {
        Some(When { date: self.start()?, time: self.clock(), repeat: self.repeats(), dated: true })
    }

    pub fn set_when(&mut self, w: &When) {
        self.date = w.date.format("%Y-%m-%d").to_string();
        self.time = w.time.map(|t| t.format("%H:%M").to_string()).unwrap_or_default();
        self.repeat = w.repeat.as_str().to_string();
    }
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ScheduleFile {
    #[serde(rename = "Items", deserialize_with = "null_default")]
    pub items: Vec<ScheduleItem>,
    /// Reminders already shown ("<key>@<date time>"), so a restart doesn't show them again. Only
    /// the last few days are kept.
    #[serde(rename = "Reminded", deserialize_with = "null_default")]
    pub reminded: Vec<String>,
}

/// A to-do's due moment, written "2026-12-07" or "2026-12-07 15:00".
pub fn due_of(due: &str) -> Option<(NaiveDate, Option<NaiveTime>)> {
    let due = due.trim();
    if due.is_empty() {
        return None;
    }
    let (d, t) = match due.split_once(' ') {
        Some((d, t)) => (d, Some(t)),
        None => (due, None),
    };
    let date = NaiveDate::parse_from_str(d, "%Y-%m-%d").ok()?;
    let time = t.and_then(|t| NaiveTime::parse_from_str(t, "%H:%M").ok());
    Some((date, time))
}

pub fn due_string(date: NaiveDate, time: Option<NaiveTime>) -> String {
    match time {
        Some(t) => format!("{} {}", date.format("%Y-%m-%d"), t.format("%H:%M")),
        None => date.format("%Y-%m-%d").to_string(),
    }
}
