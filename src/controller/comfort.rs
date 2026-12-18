//! Calm motion, power saving and Windows' own Do not disturb: what Windows says (its Animation
//! effects switch, energy saver, the charger, Do not disturb) reaches the slices through here.

use super::*;
use crate::features::comfort::Effects;
use crate::services::system_prefs::{energy_saver_on, windows_animations_on, WindowsDndWatcher};

impl AppController {
    /// What's toned down right now (calm motion, power saving).
    pub(crate) fn comfort_fx(&self) -> Effects {
        self.comfort.effects(&self.store.s)
    }

    /// The sound bars as they show now (0 full · 1 light · 2 off): off while saving power pauses them.
    pub(crate) fn waveform_now(&self) -> i32 {
        if self.comfort_fx().no_bars {
            2
        } else {
            self.store.s.waveform
        }
    }

    /// Do Not Disturb as it is: your own switch, or Windows' while the island follows it.
    pub(crate) fn dnd_now(&self) -> bool {
        self.notes.dnd(&self.store.s)
    }

    /// Starts watching Windows' Do not disturb (once Qt is up). Where Windows doesn't have it, the
    /// island's own switch is all there is.
    pub(super) fn start_windows_dnd(&mut self) {
        if self.windows_dnd.is_some() {
            return;
        }
        if let Some(w) = WindowsDndWatcher::start(self.sink.clone()) {
            self.notes.set_windows_dnd(w.initially_on);
            self.windows_dnd = Some(w);
        }
    }

    /// Windows' Do not disturb went on or off: the island's follows (while it follows Windows),
    /// with the same notes as its own switch.
    pub(super) fn windows_dnd_changed(&mut self, on: bool) {
        let before = self.dnd_now();
        if !self.notes.set_windows_dnd(on) {
            return;
        }
        let after = self.dnd_now();
        if before != after {
            qt::sync_tray(after, self.toggles.caffeine());
            let accent = self.accent();
            let mut toast = self.notes.dnd_toast(after, self.store.s.notify_history, accent);
            if after {
                toast = toast.subtitle("Windows' Do not disturb is on: notifications wait until it's off");
            }
            self.post_toast(toast);
        }
        self.push_island();
        self.push_settings();
    }

    /// A power broadcast: energy saver or the charger may have changed what's saved.
    pub(super) fn power_prefs_changed(&mut self) {
        let b = self.power.battery();
        let before = self.comfort_fx();
        if self.comfort.set_power(energy_saver_on(), !b.no_battery && !b.ac_online) {
            self.comfort_changed(before);
        }
    }

    /// Windows broadcast a setting change: its Animation effects switch, maybe.
    pub(super) fn system_prefs_changed(&mut self) {
        let before = self.comfort_fx();
        if self.comfort.set_windows_animations(windows_animations_on()) {
            self.comfort_changed(before);
        }
    }

    /// The settings or Windows changed what's toned down: re-publish what shows it.
    pub(crate) fn comfort_changed(&mut self, before: Effects) {
        let now = self.comfort_fx();
        if now != before {
            crate::app_info::log_trace(&format!("comfort: {:?}", now));
            self.push_theme();
            self.push_media();
            self.push_island();
        }
        self.push_settings();
    }
}
