//! Showing toasts: where a new one goes (`Toasts::route`), what dismissing one does, and the toasts
//! the controller makes itself (OSDs, battery notes, the welcome, the party).

use super::*;
use crate::features::power::PowerUpdate;
use crate::features::toasts::{Route, ToastAction, ToastEvent, PRI_DROP, PRI_OSD, PRI_SYSTEM};
use chrono::{Local, Timelike};

impl AppController {
    pub fn post_toast(&mut self, mut ev: ToastEvent) {
        ev.started_at = Instant::now();
        ev.remain_ms = ev.duration_ms;
        let quiet_fs = self.presence.fullscreen() && self.store.s.fullscreen_quiet;
        match Toasts::route(&ev, quiet_fs, self.shell.expanded, !self.shell.overlay.is_empty()) {
            Route::MiniPing => {
                let col = if ev.kind == "track" { self.media.art_color() } else { ev.accent };
                qt::emit_mini_ping(&col);
                return;
            }
            Route::Queue => {
                self.toasts.enqueue(ev);
                return;
            }
            Route::Drop => return,
            Route::CollapseFirst => self.collapse(),
            Route::Show => {}
        }
        if self.toasts.show(ev) {
            self.push_active_event();
            self.push_island();
        }
    }

    pub fn dismiss_toast(&mut self) {
        let old = self.toasts.dismiss(self.shell.is_open());
        if old.is_some_and(|o| matches!(o.click_action, ToastAction::StopAlarm)) {
            stop_alarm_sound();
        }
        self.push_active_event();
        self.push_island();
    }

    /// "Drop to add to Shelf" while files hover over the island; stays until drop or leave.
    pub(crate) fn post_drop_hint(&mut self) {
        if self.toasts.showing_kind("drop") {
            return;
        }
        let hint = ToastEvent::new("drop", "drop", PRI_DROP, 60_000)
            .glyph("\u{E896}")
            .accent(self.accent())
            .title("Drop to add to Shelf");
        self.post_toast(hint);
    }

    pub(crate) fn clear_drop_hint(&mut self) {
        if self.toasts.showing_kind("drop") {
            self.dismiss_toast();
        }
    }

    pub fn show_volume_osd(&mut self, level: f32, muted: bool) {
        let pct = (level * 100.0).round() as i32;
        let glyph = if muted || pct <= 0 {
            "\u{E74F}"
        } else if pct <= 33 {
            "\u{E993}"
        } else if pct <= 66 {
            "\u{E994}"
        } else {
            "\u{E995}"
        };
        let osd = ToastEvent::new("osd-volume", "osd", PRI_OSD, self.store.s.osd_ms.max(800) as u64)
            .glyph(glyph)
            .accent(self.accent())
            .title("Volume")
            .value(
                if muted { 0.0 } else { level as f64 },
                if muted { "—".to_string() } else { pct.to_string() },
            )
            .slider("volume");
        self.post_toast(osd);
    }

    pub fn show_brightness_osd(&mut self, pct: i32) {
        let p = pct.clamp(0, 100);
        let osd = ToastEvent::new("osd-brightness", "osd", PRI_OSD, self.store.s.osd_ms.max(800) as u64)
            .glyph("\u{E706}")
            .accent(self.accent())
            .title("Brightness")
            .value((p as f64) / 100.0, p.to_string())
            .slider("brightness");
        self.post_toast(osd);
    }

    /// Reads the battery: charger in / out, low and critical notes (`from_broadcast`: Windows said
    /// the power state changed, so the pill re-publishes even if the numbers look the same).
    pub fn check_battery_events(&mut self, from_broadcast: bool) {
        let b = crate::services::power_sys::query_battery();
        let Some(PowerUpdate { notes, changed }) = self.power.update(b, &self.store.s) else {
            return;
        };
        let t = self.tokens();
        for note in notes {
            let ev = self.power.toast(note, &t, &self.store.s);
            self.post_toast(ev);
        }
        if from_broadcast || changed {
            self.push_island();
        }
    }

    /// The welcome toast ("Good evening, Alex"), at start or from Settings' preview.
    /// At start: the last run ended in a crash, or an update was rolled back because the new build
    /// couldn't start. Said once; the details are in error.log (Settings → Advanced → data folder).
    pub fn tell_about_last_run(&mut self) {
        let app = crate::app_info::APP_NAME;
        if let Some(v) = crate::updater::take_rolled_back() {
            let note = ToastEvent::system("update-rolled-back", PRI_SYSTEM, 9000)
                .queueable()
                .glyph("\u{E7BA}")
                .accent(self.accent())
                .title(format!("The update to v{} didn't start", v))
                .subtitle(format!("So v{} is back. What happened is in error.log", crate::app_info::VERSION))
                .on_click(ToastAction::OpenSettings("advanced"));
            self.post_toast(note);
        } else if let Some((when, what)) = crate::crash::take_last_crash() {
            crate::app_info::log_write(&format!("(the last run ended in a crash, {}: {})", when, what));
            let note = ToastEvent::system("last-crash", PRI_SYSTEM, 8000)
                .queueable()
                .glyph("\u{E7BA}")
                .accent(self.accent())
                .title(format!("{} closed unexpectedly", app))
                .subtitle(format!("At {}. What happened is in error.log", crate::crash::friendly_when(&when)))
                .on_click(ToastAction::OpenSettings("advanced"));
            self.post_toast(note);
        }
    }

    /// Data files that were there but couldn't be read, and were moved aside so no save could
    /// overwrite them (`store::read_data_json`): a note naming the first, a click shows it.
    pub fn tell_about_kept_aside(&mut self) {
        let kept = crate::store::take_kept_aside();
        let Some(first) = kept.first() else { return };
        let aside = first.aside.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
        let more = if kept.len() > 1 {
            format!(" (+{} more in error.log)", kept.len() - 1)
        } else {
            String::new()
        };
        let note = ToastEvent::system("data-kept-aside", PRI_SYSTEM, 10000)
            .queueable()
            .glyph("\u{E7BA}")
            .accent(self.tokens().red.to_qml())
            .title(format!("Couldn't read {}", first.file))
            .subtitle(format!("Started without it. What was in it is safe in {}{}", aside, more))
            .on_click(ToastAction::RevealFile(first.aside.clone()));
        self.post_toast(note);
    }

    pub fn preview_welcome(&mut self) {
        let dt = Local::now();
        let hr = dt.hour();
        let (part, glyph, col) = match hr {
            5..=11 => ("morning", "\u{E706}", "#ff9f0a"),
            12..=17 => ("afternoon", "\u{E706}", "#ff6b35"),
            _ => (if hr >= 18 { "evening" } else { "night" }, "\u{E708}", "#5e5ce6"),
        };
        let s = &self.store.s;
        let uname = s.user_name.trim();
        let title = if !s.greeting_text.trim().is_empty() {
            s.greeting_text.replace("{name}", if uname.is_empty() { "friend" } else { uname })
        } else if uname.is_empty() {
            format!("Good {}", part)
        } else {
            format!("Good {}, {}", part, uname)
        };
        let open_n = crate::features::todos::open_count(&self.store.todos);
        let sub = if open_n > 0 {
            format!(
                "{}  ·  {} open to-do{}",
                dt.format("%A, %B %-d"),
                open_n,
                if open_n == 1 { "" } else { "s" }
            )
        } else {
            dt.format("%A, %B %-d").to_string()
        };
        let welcome = ToastEvent::new("welcome", "welcome", PRI_SYSTEM, 4500)
            .queueable()
            .glyph(glyph)
            .accent(col)
            .title(title)
            .subtitle(sub)
            .on_click(ToastAction::OpenPage("home"));
        self.post_toast(welcome);
    }

    /// The easter egg: the light show (or only confetti, with its moment off) and a note; it's
    /// remembered as found.
    pub fn trigger_party(&mut self) {
        use crate::features::toggles::LIGHT_SHOW_MS;
        let show_ms = crate::motion::dur_ms(&self.store.s, self.comfort_fx().motion(), "lightshow", LIGHT_SHOW_MS);
        let Some(seed) = self.toggles.start_party(Instant::now(), show_ms) else {
            return;
        };
        if !self.store.s.easter_egg {
            self.store.s.easter_egg = true;
            self.store.save_settings();
            self.push_settings();
        }
        let toast = crate::features::toggles::party_toast(&self.store.s.user_name, show_ms.is_some());
        self.post_toast(toast);
        qt::emit_party(seed);
        self.push_island();
    }
}
