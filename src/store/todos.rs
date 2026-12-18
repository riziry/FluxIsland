//! To-do items, timestamped in .NET ticks like v1 wrote them.

use super::*;

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct TodoItem {
    #[serde(rename = "Text", deserialize_with = "null_default")]
    pub text: String,
    #[serde(rename = "Done")]
    pub done: bool,
    #[serde(rename = "Created")]
    pub created: i64,
    /// When it's due: "2026-12-07" or "2026-12-07 15:00" (empty: no date). It then shows on the
    /// Calendar page and reminds you (see `schedule::due_of`).
    #[serde(rename = "Due", deserialize_with = "null_default", skip_serializing_if = "String::is_empty")]
    pub due: String,
    /// The day the last "overdue" note for it went out ("2026-12-09"; empty: none yet for this
    /// due date). A new due date clears it (see `features::todos::overdue_notes_due`).
    #[serde(rename = "OverdueNoted", deserialize_with = "null_default", skip_serializing_if = "String::is_empty")]
    pub overdue_noted: String,
    /// "" or a repeat ("daily", "weekly", "biweekly", "monthly", …: `when::Repeat`): ticked off, it
    /// moves on to its next day instead of being done ("water plants every monday").
    #[serde(rename = "Repeat", default, deserialize_with = "null_default", skip_serializing_if = "String::is_empty")]
    pub repeat: String,
}

impl Default for TodoItem {
    fn default() -> Self {
        Self::new(String::new())
    }
}

pub(super) const DOTNET_UNIX_EPOCH_TICKS: i64 = 621_355_968_000_000_000;

pub fn dotnet_now_ticks() -> i64 {
    let now = Local::now();
    let local_naive = now.naive_local();
    let secs = local_naive.and_utc().timestamp();
    let nanos = local_naive.and_utc().timestamp_subsec_nanos() as i64;
    DOTNET_UNIX_EPOCH_TICKS + secs * 10_000_000 + nanos / 100
}

impl TodoItem {
    pub fn new(text: String) -> Self {
        Self {
            text,
            done: false,
            created: dotnet_now_ticks(),
            due: String::new(),
            overdue_noted: String::new(),
            repeat: String::new(),
        }
    }

    pub fn age_label(&self) -> String {
        if self.created <= 0 {
            return String::new();
        }
        let now_ticks = dotnet_now_ticks();
        let diff_secs = ((now_ticks - self.created) / 10_000_000).max(0);
        if diff_secs < 60 {
            "now".to_string()
        } else if diff_secs < 3600 {
            format!("{}m", diff_secs / 60)
        } else if diff_secs < 86_400 {
            format!("{}h", diff_secs / 3600)
        } else if diff_secs < 7 * 86_400 {
            format!("{}d", diff_secs / 86_400)
        } else {
            let unix_secs = (self.created - DOTNET_UNIX_EPOCH_TICKS) / 10_000_000;
            if let Some(dt) = chrono::DateTime::from_timestamp(unix_secs, 0) {
                let months = [
                    "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov",
                    "Dec",
                ];
                let m = months.get((dt.month0()) as usize).copied().unwrap_or("Jan");
                format!("{} {}", m, dt.day())
            } else {
                format!("{}d", diff_secs / 86_400)
            }
        }
    }
}

