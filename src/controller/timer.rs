//! Countdown glue: starting, pausing and cancelling republish the Timer page and the pill; a phase
//! or a countdown that runs out chimes, pings and tells.

use super::*;
use crate::features::timer::{phase_accent, phase_toast, session_complete_toast, FocusStep};

impl AppController {
    /// A plain countdown (presets, the launcher, `--ipc timer <secs>`).
    pub fn start_timer_secs(&mut self, secs: f64) {
        self.timer.start(secs);
        self.timer_changed();
    }

    /// A countdown with a name ("Tea"), said when it ends.
    pub fn start_timer_named(&mut self, secs: f64, label: &str) {
        self.timer.start_named(secs, label);
        self.timer_changed();
    }

    /// What's typed in the Timer page's field: how it reads ("4 min · Tea", "28 min, until
    /// 23:00"), or nothing when it can't start a timer. `go`: start it.
    pub fn timer_typed(&mut self, text: &str, go: bool) {
        let now = chrono::Local::now().naive_local();
        let ask = crate::launcher::duration::parse_timer_ask(text, now, true);
        if go {
            if let Some(a) = ask {
                self.start_timer_named(a.secs as f64, &a.label);
            }
            return;
        }
        let read = match &ask {
            None => String::new(),
            Some(a) => {
                let len = crate::launcher::duration::fmt_duration(a.secs);
                let len = match a.until {
                    Some(t) => format!("{}, until {}", len, crate::when::fmt_time(t, self.store.s.clock_24h)),
                    None => len,
                };
                if a.label.is_empty() { len } else { format!("{} · {}", len, a.label) }
            }
        };
        if self.timer.set_typed(read) {
            self.push_timer();
        }
    }

    pub fn start_focus_session(&mut self) {
        self.timer.start_focus(&self.store.s);
        self.timer_changed();
    }

    pub fn toggle_timer_pause(&mut self) {
        if self.timer.toggle_pause() {
            self.timer_changed();
        }
    }

    pub(super) fn cancel_timer(&mut self) {
        self.timer.cancel();
        self.timer_changed();
    }

    /// The Timer page and the pill show the countdown.
    pub(super) fn timer_changed(&mut self) {
        self.push_timer();
        self.push_island();
    }

    /// Moves a Focus session on: its countdown ran out (`skipped` false: chime and tell) or Skip
    /// was pressed.
    pub fn advance_focus(&mut self, skipped: bool) {
        let t = self.tokens();
        let s = &self.store.s;
        match self.timer.advance(skipped, s) {
            FocusStep::NoSession => {}
            FocusStep::Complete { rounds, focused_mins } => {
                self.timer_changed();
                if !skipped && self.store.s.timer_sound {
                    play_chime_sound();
                }
                self.post_toast(session_complete_toast(rounds, focused_mins, &t));
            }
            FocusStep::Next { phase, round, rounds, secs } => {
                let auto_next = s.focus_auto_next;
                let sound = s.timer_sound;
                self.timer_changed();
                qt::emit_mini_ping(&phase_accent(phase, &t));
                if skipped {
                    return;
                }
                if sound {
                    play_chime_sound();
                }
                self.post_toast(phase_toast(phase, round, rounds, secs, auto_next, &t));
            }
        }
    }

    /// A plain countdown ran out: the alarm (if on), a shake, and "Time's up!" until clicked.
    pub(super) fn timer_finished(&mut self) {
        if self.store.s.timer_sound {
            play_alarm_sound();
        }
        qt::emit_shake();
        let toast = self.timer.finished_toast(&self.tokens());
        self.post_toast(toast);
        self.timer_changed();
    }
}
