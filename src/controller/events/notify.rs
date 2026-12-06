//! App notifications from Windows' notification listener.

use super::*;
use crate::features::notifications::Incoming;

impl AppController {
    pub(super) fn on_notify_event(&mut self, ev: AppEvent) {
        match ev {
            AppEvent::AppNotification { app, aumid, title, body, icon } => {
                // kept for the notification center first (even while Do Not Disturb holds it back)
                if self.inbox.record_app(&app, &aumid, &title, &body, icon.as_ref(), &self.store.s) {
                    self.push_notifications();
                    self.push_island();
                }
                let note = Incoming { app, aumid, title, body, icon };
                let accent = self.accent();
                if let Some(toast) = self.notes.receive(note, &self.store.s, accent) {
                    self.post_toast(toast);
                }
            }
            AppEvent::NotifyStatus(st) => {
                self.notes.set_status(st);
                self.push_settings();
            }
            _ => {}
        }
    }
}
