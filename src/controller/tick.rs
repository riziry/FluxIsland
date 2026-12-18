//! The Qt event loop hooks: startup (`on_ready`), the adaptive tick (`on_tick`: each subsystem gets
//! its turn, then the tick rate is chosen for what's on screen) and QML actions.

use super::*;
use crate::features::timer::TimerTick;
use crate::features::toasts::{ToastAction, ToastEvent, ToastTick, PRI_SYSTEM};
use crate::qt::QtHandler;
use crate::services::hotkeys::island_monitor_rects;
use chrono::Local;
use serde_json::Value;
use std::time::Duration;
use windows::Win32::Foundation::{HWND, POINT};
use windows::Win32::UI::HiDpi::GetDpiForWindow;
use windows::Win32::UI::WindowsAndMessaging::GetCursorPos;

/// When the periodic jobs last ran.
pub(super) struct Schedule {
    start: Instant,
    welcome_checked: bool,
    /// "%Y-%m-%d %H:%M:%S" of the last tick (the clock re-publishes on a new second / minute)
    last_clock: String,
    stats_at: Instant,
    battery_at: Instant,
    topology_at: Instant,
    /// Debounced settings.json write (set while a slider is being dragged).
    pub save_due: Option<Instant>,
    /// Debounced write of the extensions' data (`ext.store`; each extension's `data.save_ms`).
    pub ext_save_due: Option<Instant>,
    /// Current bridge tick interval (adaptive: fast while something is on screen, slow when idle)
    tick_ms: i32,
    /// the startup timeline notes the first tick
    first_tick_seen: bool,
}

impl Schedule {
    pub fn new(now: Instant) -> Self {
        Self {
            start: now,
            welcome_checked: false,
            last_clock: String::new(),
            stats_at: now,
            battery_at: now,
            topology_at: now,
            save_due: None,
            ext_save_due: None,
            tick_ms: 50,
            first_tick_seen: false,
        }
    }
}

/// A step of the startup timeline (FLUX_DEBUG).
fn mark(label: &str) {
    crate::app_info::startup_mark(label);
}

/// True (and restarts the period) when `period` has passed since `*last`.
fn every(last: &mut Instant, now: Instant, period: Duration) -> bool {
    if now.saturating_duration_since(*last) >= period {
        *last = now;
        return true;
    }
    false
}

impl QtHandler for AppController {
    fn on_ready(&mut self) {
        mark("Qt up (on_ready)");
        crate::updater::cleanup_old();
        self.svc.start(&self.sink, &self.store.s);
        // Windows' own Do not disturb (followed unless notifications:follow_windows is off)
        self.start_windows_dnd();
        mark("services started");
        self.launcher.apps_mut().reindex(self.sink.clone());
        self.ai.start(self.sink.clone(), &self.store.s);
        mark("app index + AI started");

        if !self.store.s.setup_done {
            self.windows.open_wizard(0);
        }
        // Caffeine was on when the app last ran: back on, quietly (no "Caffeine on" note at every
        // start). On this thread, like the toggle: Windows ties the request to the thread.
        if self.store.s.caffeine {
            self.toggles.set_caffeine(true);
            crate::services::power_sys::set_caffeine_execution_state(true);
        }
        self.start_config();
        // extensions being written: their folders are watched (nothing runs without one)
        self.watch_dev_folders();
        // development: the repo's FluxIsland.exe is behind target\release (the build is still
        // running, failed half-way, or the exe wasn't copied): it runs, as the build it is, and says so
        if qt::running_older_build() {
            let note = crate::features::toasts::ToastEvent::system("older-build", crate::features::toasts::PRI_SYSTEM, 7000)
                .queueable()
                .glyph("\u{E946}")
                .accent(self.accent())
                .title("This is an older build")
                .subtitle("target\\release has a newer one: let build.bat finish (it copies the exe), then start again");
            self.post_toast(note);
        }
        self.tell_about_last_run();
        self.push_all_slices();
        mark("first slices pushed");
    }

    fn on_tick(&mut self) {
        if !self.sched.first_tick_seen {
            self.sched.first_tick_seen = true;
            crate::app_info::note_first_tick();
            mark("first tick (QML loaded, event loop running)");
            // up: an update that put this build in place stands (and what it set aside can go)
            crate::updater::confirm_update();
        }
        self.drain_events();
        // a data file that couldn't be read was kept aside (at start, or an extension's later): say so
        self.tell_about_kept_aside();
        let now = Instant::now();
        self.update_visualizer(now);
        self.maybe_welcome(now);

        match self.toasts.tick(now, self.hover_paused()) {
            ToastTick::Expired => self.dismiss_toast(),
            ToastTick::Ticking => self.push_active_event(),
            ToastTick::Quiet => {}
        }

        // extensions' helper programs: started while wanted, stopped when not
        self.tick_helpers(now);

        if self.sched.save_due.is_some_and(|d| now >= d) {
            self.sched.save_due = None;
            self.store.save_settings();
            self.flush_extension_data();
        }
        if self.sched.ext_save_due.is_some_and(|d| now >= d) {
            self.sched.ext_save_due = None;
            self.flush_extension_data();
        }
        if self.toggles.party_ended(now) {
            self.push_island();
        }
        self.follow_tab(now);

        let s = &self.store.s;
        self.weather.poll(&s.weather_city, s.weather_fahrenheit, now, &self.sink);
        self.launcher.poll_files(now, &self.store.s, &self.sink);
        self.follow_song(now);
        self.update_pill_lyric(now);
        self.tick_timer(now);

        // Media timeline interpolation while Media or Home page is visible
        if self.media.playing() && self.shell.expanded {
            if self.shell.page == "media" {
                self.push_media();
            } else if self.shell.page == "home" && self.media.home_push_due(now) {
                self.push_island();
            }
        }

        if self.shell.showing("games") {
            self.tick_games(now);
        }
        self.choose_tick_rate(now);

        // A pause's grace is over: hand the pill back (otherwise it would wait for the next minute
        // push of the clock to notice)
        if self.media.pause_grace_ended(now) {
            self.push_island();
        }

        // The clock (1 s granularity; the pill re-publishes per minute, per second with seconds on)
        let clk_key = Local::now().format("%Y-%m-%d %H:%M:%S").to_string();
        if clk_key != self.sched.last_clock {
            let new_minute = self.sched.last_clock.get(..16) != clk_key.get(..16);
            self.sched.last_clock = clk_key;
            if self.store.s.clock_seconds || new_minute {
                self.push_island();
            }
            // reminders (the first tick after start counts as a new minute)
            if new_minute {
                self.check_reminders();
                // the Timer setup's "Ends at" is worked out from the time now
                if self.shell.showing("timer") && !self.timer.running() {
                    self.push_timer();
                }
            }
        }

        // System stats every 1.5 s. While the System page is open: full refresh + push. Otherwise
        // only the cheap counters, so the 60 s CPU chart is already populated when the page opens.
        if every(&mut self.sched.stats_at, now, Duration::from_millis(1500)) {
            if self.shell.showing("system") {
                self.refresh_stats();
            } else {
                self.system.sample();
            }
        }
        if every(&mut self.sched.battery_at, now, Duration::from_secs(25)) {
            self.check_battery_events(false);
        }
        // fullscreen / overlap fallback (the topology watcher usually tells first)
        if every(&mut self.sched.topology_at, now, Duration::from_secs(3)) {
            self.update_topology();
        }
    }

    fn on_action(&mut self, action: &str, payload: Value) {
        self.dispatch_qml_action(action, payload);
    }

    fn on_island_hwnd(&mut self, hwnd: HWND) {
        self.shell.island_hwnd = hwnd;
        self.update_topology();
    }

    fn on_aux_hwnd(&mut self, kind: &str, hwnd: HWND) {
        if hwnd.0.is_null() {
            self.shell.aux_hwnds.remove(kind);
        } else {
            self.shell.aux_hwnds.insert(kind.to_string(), hwnd);
        }
    }
}

impl AppController {
    /// 600 ms after start: the welcome (once per boot or every start, per Settings) or, when not
    /// started by Windows, a short "<name> is on".
    fn maybe_welcome(&mut self, now: Instant) {
        if self.sched.welcome_checked
            || now.saturating_duration_since(self.sched.start) < Duration::from_millis(600)
        {
            return;
        }
        self.sched.welcome_checked = true;
        self.maybe_whats_new();
        if self.windows.wizard_open() {
            return;
        }
        let boot_id = current_boot_id();
        let s = &self.store.s;
        if s.welcome && (s.welcome_mode == 0 || s.last_welcome_boot != boot_id) {
            self.store.s.last_welcome_boot = boot_id;
            self.store.save_settings();
            self.preview_welcome();
        } else if !self.silent_start {
            let hello = ToastEvent::system("hello", PRI_SYSTEM, 2600)
                .queueable()
                .glyph("\u{E945}")
                .accent(self.accent())
                .title(format!("{} is on", crate::app_info::APP_NAME))
                .subtitle("Click to open · right-click for menu")
                .on_click(ToastAction::OpenPage("home"));
            self.post_toast(hello);
        }
    }

    /// The first start of a newer version (an update, whichever way it came): a note that leads to
    /// what's new in Settings → About (`general:whats_new`). The version is written down either way.
    fn maybe_whats_new(&mut self) {
        let ver = crate::app_info::VERSION;
        let last = self.store.s.last_run_version.clone();
        if last == ver {
            return;
        }
        // (before 3.1 nothing wrote the version down: an island already set up was updated)
        let updated = if last.is_empty() {
            self.store.s.setup_done && !self.store.first_run
        } else {
            crate::whats_new::is_newer(ver, &last)
        };
        self.store.s.last_run_version = ver.to_string();
        self.store.save_settings();
        if !updated || !self.store.s.whats_new || self.windows.wizard_open() || crate::whats_new::notes_for(ver).is_none() {
            return;
        }
        let note = ToastEvent::system("whats-new", PRI_SYSTEM, 8000)
            .queueable()
            .glyph("\u{E734}")
            .accent(self.accent())
            .title(format!("Updated to v{}", ver))
            .subtitle("Click to see what's new")
            .on_click(ToastAction::OpenSettings("about"));
        self.post_toast(note);
    }

    /// While the island is the mini tab: the pointer near it makes it peek, resting on it reveals
    /// the pill.
    fn follow_tab(&mut self, now: Instant) {
        let hwnd = self.shell.island_hwnd;
        if !self.want_mini() || hwnd.0.is_null() {
            if self.presence.busy() {
                self.presence.leave_tab();
            }
            return;
        }
        let mut pt = POINT::default();
        if unsafe { GetCursorPos(&mut pt) }.is_err() {
            return;
        }
        let s = &self.store.s;
        let (mon, _) = island_monitor_rects(hwnd);
        let dpr = unsafe { (GetDpiForWindow(hwnd) as f64 / 96.0).max(1.0) };
        let sc = s.scale.clamp(0.6, 1.6);
        let cx = (mon.left + mon.right) / 2 + ((s.offset_x as f64) * dpr).round() as i32;
        let dx = (pt.x - cx).abs() as f64;
        let dy = (pt.y - mon.top).max(0) as f64;
        if self.presence.follow_cursor(dx, dy, sc, dpr, self.shell.hovered, now) {
            self.push_island();
        }
    }

    fn tick_timer(&mut self, now: Instant) {
        match self.timer.tick(now) {
            TimerTick::Quiet => {}
            TimerTick::PhaseEnded => self.advance_focus(false),
            TimerTick::Finished => self.timer_finished(),
            TimerTick::Show => {
                self.push_timer();
                if !self.shell.expanded || self.shell.page == "home" {
                    self.push_island();
                }
            }
        }
    }

    fn tick_games(&mut self, now: Instant) {
        let prev_best = self.store.s.game_best.get("blocks").copied().unwrap_or(0);
        if self.games.tick(now, &mut self.store.s) {
            if self.store.s.game_best.get("blocks").copied().unwrap_or(0) != prev_best {
                self.store.save_settings();
            }
            self.push_games();
        } else if matches!(self.games.active_game.as_deref(), Some("sudoku") | Some("mines")) {
            self.push_games();
        }
    }

    /// Tick fast only while something time-sensitive is on screen; a quiet closed island ticks at
    /// 5 Hz (service events still wake the controller immediately).
    fn choose_tick_rate(&mut self, now: Instant) {
        let want = if self.shell.showing("games") && self.games.needs_fast_tick() {
            16
        } else if self.shell.is_open()
            || self.toasts.is_showing()
            || self.want_mini()
            || self.presence.busy()
            || self.shell.hovered
            || self.toggles.party_pending()
            || self.shell.drag_files
        {
            50
        } else if self.lyrics_on_pill(now) {
            // the pill follows the singing: a line change lands within 0.1 s
            100
        } else {
            200
        };
        if want != self.sched.tick_ms {
            self.sched.tick_ms = want;
            qt::set_tick_ms(want);
        }
    }

    /// Run the live audio capture only while equalizer bars are on screen and music plays: the
    /// closed pill with music, or the open Media page. "Off" waveform disables it; "Reduced" posts
    /// at a calmer rate.
    fn update_visualizer(&self, now: Instant) {
        let Some(viz) = &self.svc.visualizer else { return };
        let mode = self.waveform_now(); // 0 Full · 1 Reduced · 2 Off (power saving pauses them)
        let pill_bars = !self.shell.is_open()
            && !self.toasts.is_showing()
            && !self.in_tab()
            && self.music_has_pill(now);
        let page_bars = self.shell.expanded && self.shell.overlay.is_empty() && self.shell.page == "media";
        // the easter egg's light show keeps to the song's beat (its kick, from these levels)
        let show = self.toggles.party_lights(now) && self.media.playing();
        let wanted = (mode != 2 && self.media.playing() && (pill_bars || page_bars)) || show;
        viz.set_wanted(wanted, if mode == 0 || show { 33 } else { 70 });
    }
}
