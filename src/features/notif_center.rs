//! The notification center: app notifications kept for the Notifications page, newest first,
//! saved in notifications.json (with each app's icon in notify-icons\, so the list looks the same
//! after a restart). Reminders from the calendar and notes about overdue to-dos are kept here too.
//!
//! Owns the list, what's unread, and which icons the image store has this session. Muted apps
//! aren't kept; with "show the message text" off only the app's name is (nothing of the message
//! is written to disk); while Do Not Disturb holds notifications back they're still kept, so
//! they're here afterwards.

use crate::app_info::data_dir;
use crate::features::notifications::is_muted;
use crate::gfx::BgraImage;
use crate::qt;
use crate::store::{read_data_json, write_atomic, AppSettings};
use chrono::{DateTime, Local, TimeZone};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::Arc;

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Note {
    #[serde(rename = "Id")]
    pub id: u64,
    /// "app" | "reminder" | "todo" | "ext" (an extension's: `aumid` holds its id)
    #[serde(rename = "Kind")]
    pub kind: String,
    #[serde(rename = "App")]
    pub app: String,
    #[serde(rename = "Aumid")]
    pub aumid: String,
    #[serde(rename = "Title")]
    pub title: String,
    #[serde(rename = "Body")]
    pub body: String,
    /// unix seconds
    #[serde(rename = "Time")]
    pub time: i64,
    #[serde(rename = "Read")]
    pub read: bool,
    /// the app's icon (notify-icons\<icon>.png), "" for none
    #[serde(rename = "Icon")]
    pub icon: String,
}

pub struct NotifCenter {
    notes: Vec<Note>,
    next_id: u64,
    /// icons put in the image store this session
    icons_shown: HashSet<String>,
    dir: PathBuf,
}

fn file_path(dir: &std::path::Path) -> PathBuf {
    dir.join("notifications.json")
}

/// A file name for an app's icon: its id, made safe.
fn icon_key(app: &str, aumid: &str) -> String {
    let src = if aumid.is_empty() { app } else { aumid };
    let mut h: u64 = 0xcbf29ce484222325;
    for b in src.to_lowercase().bytes() {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    format!("{:016x}", h)
}

/// A BGRA (premultiplied) icon as PNG bytes.
fn to_png(img: &BgraImage) -> Option<Vec<u8>> {
    let mut rgba = Vec::with_capacity(img.data.len());
    for px in img.data.chunks_exact(4) {
        let a = px[3] as u32;
        let un = |c: u8| if a == 0 { 0 } else { ((c as u32 * 255 + a / 2) / a).min(255) as u8 };
        rgba.extend_from_slice(&[un(px[2]), un(px[1]), un(px[0]), px[3]]);
    }
    let buf = image::RgbaImage::from_raw(img.width, img.height, rgba)?;
    let mut out = std::io::Cursor::new(Vec::new());
    buf.write_to(&mut out, image::ImageFormat::Png).ok()?;
    Some(out.into_inner())
}

/// "now", "5m", "3h", "Yesterday", "Mon", "6 Dec"
fn age(time: i64, now: DateTime<Local>) -> String {
    let Some(t) = Local.timestamp_opt(time, 0).single() else { return String::new() };
    let secs = (now - t).num_seconds().max(0);
    if secs < 60 {
        "now".to_string()
    } else if secs < 3600 {
        format!("{}m", secs / 60)
    } else if t.date_naive() == now.date_naive() {
        format!("{}h", secs / 3600)
    } else if (now.date_naive() - t.date_naive()).num_days() == 1 {
        "Yesterday".to_string()
    } else if (now.date_naive() - t.date_naive()).num_days() < 7 {
        t.format("%a").to_string()
    } else {
        t.format("%-d %b").to_string()
    }
}

/// The day a note came in, for the page's sections: "Today", "Yesterday", a weekday within the
/// week, else a date ("5 December").
fn day_label(time: i64, now: DateTime<Local>) -> String {
    let Some(t) = Local.timestamp_opt(time, 0).single() else { return String::new() };
    match (now.date_naive() - t.date_naive()).num_days() {
        i64::MIN..=0 => "Today".to_string(),
        1 => "Yesterday".to_string(),
        2..=6 => t.format("%A").to_string(),
        _ => t.format("%-d %B").to_string(),
    }
}

impl NotifCenter {
    /// The list as saved last time.
    pub fn load() -> Self {
        Self::load_from(data_dir())
    }

    pub fn load_from(dir: PathBuf) -> Self {
        let notes: Vec<Note> = read_data_json(&file_path(&dir)).unwrap_or_default();
        let next_id = notes.iter().map(|n| n.id).max().unwrap_or(0) + 1;
        Self { notes, next_id, icons_shown: HashSet::new(), dir }
    }

    fn save(&self) {
        if let Ok(json) = serde_json::to_string(&self.notes) {
            write_atomic(&file_path(&self.dir), json.as_bytes());
        }
    }

    pub fn unread(&self) -> usize {
        self.notes.iter().filter(|n| !n.read).count()
    }

    fn push(&mut self, mut n: Note, max: i32) {
        n.id = self.next_id;
        self.next_id += 1;
        self.notes.insert(0, n);
        self.notes.truncate(max.clamp(10, 1000) as usize);
        self.save();
    }

    /// Keeps an app notification (unless history is off or the app is muted). True when the list
    /// changed.
    pub fn record_app(
        &mut self,
        app: &str,
        aumid: &str,
        title: &str,
        body: &str,
        icon: Option<&BgraImage>,
        s: &AppSettings,
    ) -> bool {
        if !s.notify_history || is_muted(app, &s.notify_muted) {
            return false;
        }
        let key = icon.map(|_| icon_key(app, aumid)).unwrap_or_default();
        if let Some(img) = icon {
            let dir = self.dir.join("notify-icons");
            let path = dir.join(format!("{}.png", key));
            // once per app per session (icons rarely change; the file keeps it for later)
            if !self.icons_shown.contains(&key) {
                if let Some(png) = to_png(img) {
                    write_atomic(&path, &png);
                }
                qt::set_image(format!("notif_icon/{}", key), Arc::new(img.clone()));
                self.icons_shown.insert(key.clone());
            }
        }
        let (title, body) = if s.notify_show_text {
            (title.to_string(), body.to_string())
        } else {
            (app.to_string(), "New notification".to_string())
        };
        self.push(
            Note {
                kind: "app".into(),
                app: app.to_string(),
                aumid: aumid.to_string(),
                title,
                body,
                time: Local::now().timestamp(),
                icon: key,
                ..Default::default()
            },
            s.notify_history_max,
        );
        true
    }

    /// Keeps a calendar reminder.
    pub fn record_reminder(&mut self, title: &str, body: &str, s: &AppSettings) -> bool {
        self.record_own("reminder", "Calendar", title, body, s)
    }

    /// Keeps a note about overdue to-dos.
    pub fn record_todo(&mut self, title: &str, body: &str, s: &AppSettings) -> bool {
        self.record_own("todo", "To-do", title, body, s)
    }

    /// Keeps an extension's note (`ext.notify`); `name` is the extension's, `ext` its id (a click
    /// opens it).
    pub fn record_ext(&mut self, name: &str, ext: &str, title: &str, body: &str, s: &AppSettings) -> bool {
        if !self.record_own("ext", name, title, body, s) {
            return false;
        }
        if let Some(n) = self.notes.first_mut() {
            n.aumid = ext.to_string();
            self.save();
        }
        true
    }

    /// A note of the island's own (it isn't an app's message, so "show the message text" doesn't
    /// apply).
    fn record_own(&mut self, kind: &str, app: &str, title: &str, body: &str, s: &AppSettings) -> bool {
        if !s.notify_history {
            return false;
        }
        self.push(
            Note {
                kind: kind.into(),
                app: app.into(),
                title: title.to_string(),
                body: body.to_string(),
                time: Local::now().timestamp(),
                ..Default::default()
            },
            s.notify_history_max,
        );
        true
    }

    pub fn get(&self, id: u64) -> Option<&Note> {
        self.notes.iter().find(|n| n.id == id)
    }

    pub fn dismiss(&mut self, id: u64) -> bool {
        let before = self.notes.len();
        self.notes.retain(|n| n.id != id);
        let changed = self.notes.len() != before;
        if changed {
            self.save();
        }
        changed
    }

    /// Everything from one app gone (the page's per-app clear).
    pub fn dismiss_app(&mut self, app: &str) -> bool {
        let before = self.notes.len();
        self.notes.retain(|n| n.app != app);
        let changed = self.notes.len() != before;
        if changed {
            self.save();
        }
        changed
    }

    pub fn clear(&mut self) -> bool {
        if self.notes.is_empty() {
            return false;
        }
        self.notes.clear();
        self.save();
        true
    }

    /// The page was seen: everything on it is read.
    pub fn mark_read(&mut self) -> bool {
        if self.notes.iter().all(|n| n.read) {
            return false;
        }
        for n in &mut self.notes {
            n.read = true;
        }
        self.save();
        true
    }

    /// The Notifications slice.
    pub fn slice(&mut self, s: &AppSettings) -> Value {
        let now = Local::now();
        let mut items = Vec::with_capacity(self.notes.len());
        for n in &self.notes {
            let icon_url = if n.icon.is_empty() {
                String::new()
            } else {
                // after a restart: the icon comes back from its file the first time it's needed
                if !self.icons_shown.contains(&n.icon) {
                    let path = self.dir.join("notify-icons").join(format!("{}.png", n.icon));
                    if let Some(img) = std::fs::read(&path).ok().and_then(|b| BgraImage::from_bytes(&b, Some(96))) {
                        qt::set_image(format!("notif_icon/{}", n.icon), Arc::new(img));
                    }
                    self.icons_shown.insert(n.icon.clone());
                }
                format!("image://flux/notif_icon/{}", n.icon)
            };
            // under a "Yesterday" or older section a row says when on that day, not how long ago
            let day = day_label(n.time, now);
            let when = if day == "Today" {
                age(n.time, now)
            } else {
                Local
                    .timestamp_opt(n.time, 0)
                    .single()
                    .map(|t| crate::when::fmt_time(t.time(), s.clock_24h))
                    .unwrap_or_default()
            };
            items.push(json!({
                "id": n.id,
                "kind": n.kind,
                "app": n.app,
                "title": n.title,
                "body": n.body,
                "age": when,
                "day": day,
                "iconUrl": icon_url,
                "read": n.read,
            }));
        }
        json!({
            "items": items,
            "count": self.notes.len(),
            "unread": self.unread(),
            "history": s.notify_history,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_dir(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("flux-notif-test-{}-{}", name, std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        let _ = std::fs::create_dir_all(&d);
        d
    }

    #[test]
    fn keeps_newest_first_and_survives_a_restart() {
        let dir = temp_dir("keep");
        let mut s = AppSettings::default();
        s.notify_history_max = 10;
        s.notify_muted = vec!["spam".into()];
        let mut c = NotifCenter::load_from(dir.clone());
        assert!(c.record_app("Slack", "slack", "Hi", "there", None, &s));
        assert!(!c.record_app("SpamApp", "", "x", "y", None, &s), "muted apps aren't kept");
        for i in 0..12 {
            c.record_app("Mail", "", &format!("m{}", i), "", None, &s);
        }
        assert_eq!(c.notes.len(), 10, "the oldest go past the limit");
        assert_eq!(c.notes[0].title, "m11");
        assert_eq!(c.unread(), 10);

        let mut again = NotifCenter::load_from(dir.clone());
        assert_eq!(again.notes.len(), 10);
        assert!(again.mark_read());
        assert_eq!(again.unread(), 0);
        let id = again.notes[0].id;
        assert!(again.dismiss(id));
        assert!(again.dismiss_app("Mail"));
        assert!(!again.clear());
        // new ids never repeat an old one
        again.record_app("Slack", "", "new", "", None, &s);
        assert!(again.notes[0].id > id);
    }

    #[test]
    fn private_text_isnt_kept() {
        let dir = temp_dir("private");
        let mut s = AppSettings::default();
        s.notify_show_text = false;
        let mut c = NotifCenter::load_from(dir.clone());
        c.record_app("WhatsApp", "", "Secret", "message", None, &s);
        assert_eq!((c.notes[0].title.as_str(), c.notes[0].body.as_str()), ("WhatsApp", "New notification"));
        let raw = std::fs::read_to_string(dir.join("notifications.json")).unwrap();
        assert!(!raw.contains("Secret"));
        s.notify_history = false;
        assert!(!c.record_app("WhatsApp", "", "a", "b", None, &s));
    }

    #[test]
    fn the_islands_own_notes_are_kept_whole() {
        let dir = temp_dir("own");
        let mut s = AppSettings::default();
        // (their text is the island's own, not an app's message)
        s.notify_show_text = false;
        let mut c = NotifCenter::load_from(dir.clone());
        assert!(c.record_reminder("Dentist", "Calendar · In 10 min · 15:00", &s));
        assert!(c.record_todo("pay rent", "Overdue · was due yesterday", &s));
        let n = &c.notes[0];
        assert_eq!((n.kind.as_str(), n.app.as_str(), n.title.as_str()), ("todo", "To-do", "pay rent"));
        assert_eq!(c.notes[1].kind, "reminder");
        let v = c.slice(&s);
        assert_eq!(v["items"][0]["kind"], "todo");
        assert_eq!(v["unread"], 2);
        s.notify_history = false;
        assert!(!c.record_todo("x", "y", &s));
    }

    #[test]
    fn icons_round_trip_through_png() {
        let img = BgraImage { width: 2, height: 1, data: vec![10, 20, 30, 255, 0, 0, 0, 0] };
        let png = to_png(&img).unwrap();
        let back = BgraImage::from_bytes(&png, None).unwrap();
        assert_eq!((back.width, back.height), (2, 1));
        assert_eq!(&back.data[..4], &[10, 20, 30, 255]);
        assert_eq!(icon_key("App", ""), icon_key("app", ""));
    }
}
