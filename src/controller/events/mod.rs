//! Background events (`AppEvent`, sent by the services over the channel) handled on the main thread.
//!
//! `handle_app_event` sorts each event into its domain's file; the match is exhaustive, so a new
//! `AppEvent` variant has to be given a home here before it compiles.

mod ai;
mod input;
mod launcher;
mod media;
mod notify;
mod system;

use super::*;

impl AppController {
    pub(crate) fn drain_events(&mut self) {
        crate::services::wake_taken();
        // a window being dragged reports every step: the windows are looked at once for all of them
        let mut topology = false;
        while let Ok(ev) = self.rx.try_recv() {
            if matches!(ev, AppEvent::WindowTopologyChanged) {
                topology = true;
                continue;
            }
            self.handle_app_event(ev);
        }
        if topology {
            self.update_topology();
        }
    }

    fn handle_app_event(&mut self, ev: AppEvent) {
        use AppEvent as E;
        match ev {
            E::Ipc { .. }
            | E::HotkeyPressed { .. }
            | E::BounceHotkey { .. }
            | E::WinKeyAction { .. }
            | E::ClipboardUpdated { .. }
            | E::ClipImageReady { .. }
            | E::OutsideMouseDown { .. }
            | E::WindowTopologyChanged { .. } => self.on_input_event(ev),
            E::ConfigChanged { .. }
            | E::ExtensionFilesChanged { .. }
            | E::ExtHelperLine { .. }
            | E::ExtHelperStderr { .. }
            | E::ExtHelperExited { .. }
            | E::ExtensionFetched { .. }
            | E::ExtensionInstalled { .. }
            | E::ExtensionUpdates { .. }
            | E::PowerBroadcast { .. }
            | E::WindowsDnd { .. }
            | E::SystemPrefsChanged { .. }
            | E::DisplayChanged { .. }
            | E::AudioRehook { .. }
            | E::VolumeChanged { .. }
            | E::MicMuteChanged { .. }
            | E::BrightnessChanged { .. }
            | E::NetworkChanged { .. }
            | E::BluetoothChanged { .. }
            | E::CpuTempRead { .. }
            | E::UpdaterStateChanged { .. }
            | E::InstallFinished { .. }
            | E::UpdaterAutoFound { .. }
            | E::UpdaterRestart { .. }
            | E::WeatherLoaded { .. }
            | E::PrivacyChanged { .. } => self.on_system_event(ev),
            E::AppNotification { .. }
            | E::NotifyStatus { .. } => self.on_notify_event(ev),
            E::MediaUpdated { .. }
            | E::MediaSessionsCount { .. }
            | E::LyricsLoaded { .. } => self.on_media_event(ev),
            E::AiStatusUpdated { .. }
            | E::AiThinking { .. }
            | E::AiStreamDelta { .. }
            | E::AiDone { .. }
            | E::AiModelsLoaded { .. }
            | E::AiUsageLoaded { .. }
            | E::SudokuGenerated { .. } => self.on_ai_event(ev),
            E::AppsIndexed { .. }
            | E::FilesIndexed { .. }
            | E::AppIconsBatch { .. }
            | E::WallpaperApplied { .. }
            | E::LocalWallThumb { .. }
            | E::OnlineWallsLoaded { .. }
            | E::OnlineWallThumb { .. }
            | E::OnlineWallDownloadProgress { .. }
            | E::OnlineWallDownloaded { .. } => self.on_launcher_event(ev),
        }
    }
}
