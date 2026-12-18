//! Quick toggles that touch Windows state: Caffeine (keep awake) and Do Not Disturb.

use super::*;
use crate::features::toggles::caffeine_toast;
use crate::services::power_sys::set_caffeine_execution_state;

impl AppController {
    pub fn set_caffeine(&mut self, on: bool) {
        self.toggles.set_caffeine(on);
        set_caffeine_execution_state(on);
        // remembered: a restart or an update keeps the PC awake if it was
        if self.store.s.caffeine != on {
            self.store.s.caffeine = on;
            self.store.save_settings();
        }
        qt::sync_tray(self.dnd_now(), on);
        let toast = caffeine_toast(on, &self.tokens());
        self.post_toast(toast);
        self.push_island();
    }

    /// Your own Do Not Disturb switch. Turned off while Windows' own is still on (and followed),
    /// it stays on, and the note says where to turn it off.
    pub fn set_do_not_disturb(&mut self, on: bool) {
        self.store.s.do_not_disturb = on;
        self.store.save_settings();
        let now_on = self.dnd_now();
        qt::sync_tray(now_on, self.toggles.caffeine());
        let accent = self.accent();
        let toast = if !on && now_on {
            ToastEvent::system("dnd", PRI_SYSTEM, 4500)
                .glyph("\u{E708}")
                .accent(accent)
                .title("Do not disturb is on in Windows")
                .subtitle("Turn it off there, or stop following it in Settings → Notifications")
                .on_click(ToastAction::OpenSettings("notifications"))
        } else {
            self.notes.dnd_toast(on, self.store.s.notify_history, accent)
        };
        self.post_toast(toast);
        self.push_settings();
        self.push_island();
    }

    /// The Do not disturb shortcut, tray item and Home chip: flips what you see.
    pub fn toggle_do_not_disturb(&mut self) {
        let on = !self.dnd_now();
        self.set_do_not_disturb(on);
    }
}
