//! Setup wizard and updater.

use super::*;
use crate::installer;
use crate::services::AppEvent;
use crate::store::set_startup;

impl AppController {
    pub(super) fn act_setup(&mut self, action: &str, payload: Value) {
        match action {
            "wizard:open" => {
                let step = val_i64(&payload, 0) as i32;
                self.open_wizard(step);
            }
            "wizard:setStep" => {
                self.windows.set_wizard_step(val_i64(&payload, 0) as i32);
                self.push_windows();
            }
            "wizard:install" => {
                let flag = |k: &str, d: bool| payload.get(k).and_then(|v| v.as_bool()).unwrap_or(d);
                let (do_inst, desk, start_win) = (flag("doInstall", false), flag("desktop", false), flag("startup", true));
                // Copying the app and its Qt runtime takes seconds: on a worker, so the wizard
                // keeps drawing ("Installing…") instead of freezing until it's done. The answer
                // (AppEvent::InstallFinished) moves it on, or shows what went wrong.
                if !self.windows.begin_install() {
                    return;
                }
                self.push_windows();
                let sink = self.sink.clone();
                std::thread::spawn(move || {
                    let res = if do_inst && !installer::running_installed() {
                        installer::install(desk).map(|()| set_startup(start_win, Some(&installer::installed_exe())))
                    } else {
                        set_startup(start_win, None);
                        Ok(())
                    };
                    sink.send(AppEvent::InstallFinished(res));
                });
            }
            "wizard:finish" => {
                let completed = val_bool(&payload, false);
                self.store.s.setup_done = true;
                self.store.save_settings();
                self.windows.close_wizard();
                self.push_windows();
                if completed {
                    self.expand(Some("home"), true);
                }
            }
            "updater:check" => {
                if let Some(u) = &self.svc.updater {
                    u.check_async(false);
                }
            }
            "updater:install" => {
                if let Some(u) = &self.svc.updater {
                    u.install_async();
                }
            }
            _ => {}
        }
    }

    pub fn open_wizard(&mut self, step: i32) {
        self.windows.open_wizard(step);
        self.push_windows();
    }
}
