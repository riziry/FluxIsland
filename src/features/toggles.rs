//! Quick toggles: Caffeine (keep the PC awake) and party mode (the easter egg).
//!
//! Owns whether Caffeine is on (the Windows call is the caller's) and the party's timing.

use crate::features::toasts::{ToastEvent, PRI_SYSTEM};
use crate::theme::{ThemeTokens, RAINBOW};
use std::time::{Duration, Instant};

pub struct Toggles {
    caffeine: bool,
    party_until: Option<Instant>,
    /// bumped per party, so QML replays the show
    party_seed: i32,
    /// this party has the light show (else it's confetti only)
    party_lights: bool,
}

/// A party without the light show (its moment is off): the confetti and the note.
pub const PARTY_CONFETTI_MS: u64 = 4400;
/// The light show as designed, before the speed setting and its pace (QML's `LightShow.qml`).
pub const LIGHT_SHOW_MS: f64 = 10000.0;

impl Toggles {
    pub fn new() -> Self {
        Self { caffeine: false, party_until: None, party_seed: 1, party_lights: false }
    }

    pub fn caffeine(&self) -> bool {
        self.caffeine
    }

    pub fn set_caffeine(&mut self, on: bool) {
        self.caffeine = on;
    }

    pub fn party_active(&self, now: Instant) -> bool {
        self.party_until.is_some_and(|u| now < u)
    }

    /// A party is on or hasn't been noticed as over yet (the tick stays quick).
    pub fn party_pending(&self) -> bool {
        self.party_until.is_some()
    }

    pub fn party_seed(&self) -> i32 {
        self.party_seed
    }

    /// The light show is on now (the visualizer listens for its beat while a song plays).
    pub fn party_lights(&self, now: Instant) -> bool {
        self.party_lights && self.party_active(now)
    }

    /// Starts a party: the light show lasting `show_ms`, or confetti only when it's None (its
    /// moment is off). None while one is still going.
    pub fn start_party(&mut self, now: Instant, show_ms: Option<u64>) -> Option<i32> {
        if self.party_active(now) {
            return None;
        }
        self.party_lights = show_ms.is_some();
        self.party_until = Some(now + Duration::from_millis(show_ms.unwrap_or(PARTY_CONFETTI_MS)));
        self.party_seed = self.party_seed.wrapping_add(1);
        Some(self.party_seed)
    }

    /// The party just ended: true once.
    pub fn party_ended(&mut self, now: Instant) -> bool {
        match self.party_until {
            Some(u) if now >= u => {
                self.party_until = None;
                true
            }
            _ => false,
        }
    }
}

pub fn caffeine_toast(on: bool, t: &ThemeTokens) -> ToastEvent {
    ToastEvent::system("caffeine", PRI_SYSTEM, 2200)
        .glyph("\u{E706}")
        .accent(if on { t.orange.to_qml() } else { t.raised.to_qml() })
        .title(if on { "Caffeine on" } else { "Caffeine off" })
        .subtitle(if on {
            "Your PC and screen stay awake"
        } else {
            "Sleep settings are back to normal"
        })
}

pub fn party_toast(user_name: &str, lights: bool) -> ToastEvent {
    let uname = user_name.trim();
    let title = if uname.is_empty() {
        "You found the secret!".to_string()
    } else {
        format!("You found the secret, {}!", uname)
    };
    ToastEvent::system("party", PRI_SYSTEM, 4200)
        .queueable()
        .glyph("\u{E734}")
        .accent(RAINBOW[5].to_qml())
        .title(title)
        .subtitle(if lights { "Lights up! Enjoy the show" } else { "Thanks for exploring" })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_party_lasts_as_long_as_its_show_and_doesnt_stack() {
        let t0 = Instant::now();
        let mut t = Toggles::new();
        let seed = t.start_party(t0, Some(9000)).expect("starts");
        assert!(t.party_lights(t0 + Duration::from_millis(8900)));
        assert!(t.start_party(t0 + Duration::from_millis(5000), Some(9000)).is_none(), "one at a time");
        assert!(!t.party_ended(t0 + Duration::from_millis(8999)));
        assert!(t.party_ended(t0 + Duration::from_millis(9000)));
        assert!(!t.party_lights(t0 + Duration::from_millis(9000)));

        // the light show switched off: confetti only, and no beat to listen for
        let t1 = t0 + Duration::from_secs(20);
        let next = t.start_party(t1, None).expect("starts again");
        assert_ne!(next, seed, "QML plays it again");
        assert!(!t.party_lights(t1));
        assert!(t.party_active(t1 + Duration::from_millis(PARTY_CONFETTI_MS - 1)));
        assert!(!t.party_active(t1 + Duration::from_millis(PARTY_CONFETTI_MS)));
    }
}
