//! What the island tones down, and why: calm motion (your switch, or Windows' Animation effects
//! switch off) and saving power (when energy saver is on, on battery, or always: the sound bars,
//! the effects, the motion).
//!
//! Owns what Windows last said (its animation switch, energy saver, whether the PC runs on its
//! battery); the settings say what follows from it. `effects` is what the slices apply.

use crate::store::AppSettings;
use serde_json::{json, Value};

pub struct Comfort {
    windows_animations: bool,
    energy_saver: bool,
    on_battery: bool,
}

/// What's toned down right now.
#[derive(Clone, Copy, Debug, PartialEq, Default)]
pub struct Effects {
    /// No animation at all: Windows' Animation effects are off and `animation:follow_windows = off`.
    pub motion_off: bool,
    /// Calm motion: no bounces, flashes, shakes or slides; things fade and glide instead.
    pub calm: bool,
    /// Saving power now (`power:saver`).
    pub saving: bool,
    /// The sound bars are paused, and the audio capture behind them with them.
    pub no_bars: bool,
    /// The blurred artwork, the island's glow in the album's colors and the turning record are off.
    pub no_effects: bool,
}

impl Effects {
    /// What `crate::motion` needs of it.
    pub fn motion(&self) -> crate::motion::Mods {
        crate::motion::Mods { calm: self.calm, off: self.motion_off }
    }
}

/// `power:saver`: off · when energy saver is on · on battery (or energy saver) · always.
pub const SAVER_OFF: i32 = 0;
pub const SAVER_ENERGY_SAVER: i32 = 1;
pub const SAVER_BATTERY: i32 = 2;
pub const SAVER_ALWAYS: i32 = 3;

/// `animation:follow_windows`: no · calm · off.
pub const FOLLOW_NO: i32 = 0;
pub const FOLLOW_CALM: i32 = 1;
pub const FOLLOW_OFF: i32 = 2;

impl Comfort {
    pub fn new(windows_animations: bool, energy_saver: bool, on_battery: bool) -> Self {
        Self { windows_animations, energy_saver, on_battery }
    }

    /// Windows' Animation effects switch, read again. True when it changed.
    pub fn set_windows_animations(&mut self, on: bool) -> bool {
        std::mem::replace(&mut self.windows_animations, on) != on
    }

    /// Energy saver and the charger, read again. True when either changed.
    pub fn set_power(&mut self, energy_saver: bool, on_battery: bool) -> bool {
        let changed = self.energy_saver != energy_saver || self.on_battery != on_battery;
        self.energy_saver = energy_saver;
        self.on_battery = on_battery;
        changed
    }

    pub fn saving(&self, s: &AppSettings) -> bool {
        match s.power_saver {
            SAVER_OFF => false,
            SAVER_ENERGY_SAVER => self.energy_saver,
            SAVER_BATTERY => self.energy_saver || self.on_battery,
            _ => true,
        }
    }

    pub fn effects(&self, s: &AppSettings) -> Effects {
        let saving = self.saving(s);
        let windows_off = !self.windows_animations;
        Effects {
            motion_off: windows_off && s.follow_windows_motion == FOLLOW_OFF,
            calm: s.calm_motion || (windows_off && s.follow_windows_motion == FOLLOW_CALM) || (saving && s.saver_motion),
            saving,
            no_bars: saving && s.saver_bars,
            no_effects: saving && s.saver_effects,
        }
    }

    /// For Settings: what Windows says now, and what the island does about it.
    pub fn status(&self, s: &AppSettings) -> Value {
        let fx = self.effects(s);
        let why = if !fx.saving {
            String::new()
        } else if s.power_saver == SAVER_ALWAYS {
            "always".to_string()
        } else if self.energy_saver {
            "energy saver is on".to_string()
        } else {
            "on battery".to_string()
        };
        json!({
            "windowsAnimations": self.windows_animations,
            "energySaver": self.energy_saver,
            "onBattery": self.on_battery,
            "saving": fx.saving,
            "savingWhy": why,
            "calm": fx.calm,
            "motionOff": fx.motion_off,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn power_saving_follows_its_setting() {
        let mut s = AppSettings::default();
        let mut c = Comfort::new(true, false, false);
        assert_eq!(s.power_saver, SAVER_ENERGY_SAVER, "the default: when Windows saves energy");
        assert!(!c.effects(&s).saving);
        assert!(c.set_power(true, true));
        let fx = c.effects(&s);
        assert!(fx.saving && fx.no_bars && fx.no_effects && fx.calm);
        assert!(!c.set_power(true, true), "the same reading changes nothing");

        // on battery without energy saver: only the battery setting saves
        c.set_power(false, true);
        assert!(!c.effects(&s).saving);
        s.power_saver = SAVER_BATTERY;
        assert!(c.effects(&s).saving);
        s.power_saver = SAVER_OFF;
        c.set_power(true, true);
        assert_eq!(c.effects(&s), Effects::default(), "off: never, whatever Windows says");
        s.power_saver = SAVER_ALWAYS;
        c.set_power(false, false);
        assert!(c.effects(&s).saving);

        // each part has its own switch
        s.saver_bars = false;
        s.saver_motion = false;
        let fx = c.effects(&s);
        assert!(fx.saving && !fx.no_bars && fx.no_effects && !fx.calm);
    }

    #[test]
    fn windows_animation_switch_calms_or_stops_motion() {
        let mut s = AppSettings::default();
        let mut c = Comfort::new(true, false, false);
        assert!(!c.effects(&s).calm);
        assert!(c.set_windows_animations(false));
        assert_eq!(s.follow_windows_motion, FOLLOW_CALM, "the default: calm");
        let fx = c.effects(&s);
        assert!(fx.calm && !fx.motion_off);
        s.follow_windows_motion = FOLLOW_OFF;
        assert!(c.effects(&s).motion_off);
        s.follow_windows_motion = FOLLOW_NO;
        assert_eq!(c.effects(&s), Effects::default());
        // your own switch, whatever Windows says
        s.calm_motion = true;
        c.set_windows_animations(true);
        assert!(c.effects(&s).calm);
    }
}
