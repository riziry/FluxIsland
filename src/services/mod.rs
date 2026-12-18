pub mod audio;
pub mod brightness;
pub mod hotkeys;
pub mod media;
pub mod net_bt;
pub mod notify;
pub mod power_sys;
pub mod privacy;
pub mod system_prefs;
pub mod visualizer;
pub mod winkeys;

use crate::gfx::BgraImage;
use crate::theme::Color;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::Sender;

/// Set while a wake-up is on its way to the main thread: a burst of events (a pause changes the
/// playback info and the timeline at once, a window drag reports every step) wakes it once, and
/// that one tick takes them all.
static WAKE_PENDING: AtomicBool = AtomicBool::new(false);

#[derive(Clone)]
pub struct EventSink {
    tx: Sender<AppEvent>,
}

impl EventSink {
    pub fn new(tx: Sender<AppEvent>) -> Self {
        Self { tx }
    }

    pub fn send(&self, ev: AppEvent) {
        let _ = self.tx.send(ev);
        // (after the send: the main thread clears the flag before it drains, so an event is
        // either drained by a tick already on its way or wakes a new one, never left waiting)
        if !WAKE_PENDING.swap(true, Ordering::SeqCst) {
            crate::qt::wake_main_thread();
        }
    }
}

/// The main thread is about to drain the events: whatever is sent from here on wakes it again.
pub fn wake_taken() {
    WAKE_PENDING.swap(false, Ordering::SeqCst);
}

// Nobody can be looking at the screen: the session is locked or the display is off (the message
// window hears both). Work that only matters to someone watching may take it easier meanwhile.
// (Not "no input for a while": someone watching a video touches nothing and still sees it all.)
static SESSION_LOCKED: AtomicBool = AtomicBool::new(false);
static DISPLAY_OFF: AtomicBool = AtomicBool::new(false);

pub fn set_session_locked(on: bool) {
    SESSION_LOCKED.store(on, Ordering::Relaxed);
}

pub fn set_display_off(on: bool) {
    DISPLAY_OFF.store(on, Ordering::Relaxed);
}

pub fn nobody_watching() -> bool {
    SESSION_LOCKED.load(Ordering::Relaxed) || DISPLAY_OFF.load(Ordering::Relaxed)
}

#[derive(Clone, Debug)]
pub enum AppEvent {
    /// The config file (or a file it sources) was saved.
    ConfigChanged,
    /// Files changed in these extensions' development folders (their QML is built again).
    ExtensionFilesChanged(Vec<String>),
    /// A line from an extension's helper program (`gen`: which run of it).
    ExtHelperLine { id: String, gen: u64, line: String },
    /// A line an extension's helper program wrote on stderr (for its log).
    ExtHelperStderr { id: String, line: String },
    /// An extension's helper program stopped (its output ended).
    ExtHelperExited { id: String, gen: u64 },
    /// An extension from GitHub was downloaded and read, nothing installed yet (or what went wrong).
    ExtensionFetched(Result<Box<crate::extensions::install::Staged>, String>),
    /// An install / update from GitHub finished: (id, version, it was an update), or what went wrong.
    ExtensionInstalled(Result<(String, String, bool), String>),
    /// The check for extensions' updates finished: id → the newer version; what couldn't be checked.
    ExtensionUpdates { found: std::collections::HashMap<String, String>, errors: Vec<String> },
    Ipc(Vec<String>),
    HotkeyPressed(i32),
    BounceHotkey,
    ClipboardUpdated,
    /// An image copied to the clipboard, read and shrunk on a worker (`gen`: which copy it was).
    ClipImageReady { gen: u64, image: Option<std::sync::Arc<crate::clipboard::ClipImage>> },
    /// A power change: the charger, the battery, or energy saver going on or off.
    PowerBroadcast,
    DisplayChanged,
    /// Windows' own Do not disturb went on or off (`system_prefs::WindowsDndWatcher`).
    WindowsDnd(bool),
    /// Windows broadcast a setting change that may be its Animation effects switch.
    SystemPrefsChanged,
    AudioRehook,
    VolumeChanged {
        level: f32,
        muted: bool,
    },
    MicMuteChanged {
        muted: bool,
    },
    BrightnessChanged(i32),
    NetworkChanged {
        state: String,
        ssid: String,
    },
    BluetoothChanged {
        name: String,
        connected: bool,
    },
    MediaUpdated(media::MediaSnapshot),
    MediaSessionsCount(usize),
    AppNotification {
        app: String,
        aumid: String,
        title: String,
        body: String,
        icon: Option<BgraImage>,
    },
    NotifyStatus(String),
    OutsideMouseDown {
        x: i32,
        y: i32,
    },
    WindowTopologyChanged,
    WinKeyAction(String),
    AppsIndexed(Vec<crate::launcher::AppEntry>),
    /// The launcher's file index finished building (`gen`: which build it answers).
    FilesIndexed {
        gen: u32,
        index: std::sync::Arc<crate::launcher::FileIndex>,
    },
    AppIconsBatch(Vec<(usize, BgraImage)>),
    WallpaperApplied {
        path: String,
        announce: bool,
        thumb: Option<BgraImage>,
        seed: Color,
    },
    LocalWallThumb {
        gen: u32,
        idx: usize,
        img: BgraImage,
    },
    OnlineWallsLoaded {
        gen: u32,
        items: Result<(Vec<crate::launcher::OnlineWall>, bool), String>,
    },
    OnlineWallThumb {
        gen: u32,
        provider: String,
        id: String,
        img: BgraImage,
        blurred: Option<BgraImage>,
    },
    OnlineWallDownloadProgress {
        provider: String,
        id: String,
        frac: f64,
    },
    OnlineWallDownloaded {
        provider: String,
        id: String,
        apply: bool,
        result: Result<String, String>,
    },
    AiStatusUpdated(std::collections::HashMap<String, crate::ai::AiStatus>),
    AiStreamDelta(String),
    AiThinking,
    AiDone {
        provider: String,
        model: String,
        method: String,
        reply: String,
        blocks: Option<Vec<serde_json::Map<String, serde_json::Value>>>,
        new_session: Option<String>,
        err: Option<String>,
        action: String,
    },
    AiModelsLoaded {
        provider: String,
        models: Vec<(String, String)>,
    },
    AiUsageLoaded {
        provider: String,
        usage: crate::ai::UsageInfo,
    },
    SudokuGenerated {
        diff: String,
        sol: [i32; 81],
        puz: [i32; 81],
    },
    CpuTempRead(Option<f64>),
    UpdaterStateChanged,
    /// The setup wizard's install finished on its worker (`Err`: what went wrong).
    InstallFinished(Result<(), String>),
    UpdaterAutoFound(String),
    UpdaterRestart,
    WeatherLoaded {
        gen: u32,
        res: Result<crate::weather::WeatherNow, String>,
    },
    PrivacyChanged(privacy::PrivacyState),
    LyricsLoaded {
        gen: u32,
        res: Result<Option<crate::lyrics::Lyrics>, String>,
    },
}
