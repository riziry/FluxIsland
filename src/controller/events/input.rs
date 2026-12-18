//! Input events: --ipc, hotkeys, Win-key bindings, clipboard changes, clicks outside the island, window topology.

use super::*;
use crate::features::clipboard::{copied_summary, copied_toast};
use chrono::Local;
use windows::Win32::Foundation::{HWND, POINT, RECT};
use windows::Win32::UI::HiDpi::GetDpiForWindow;
use windows::Win32::UI::WindowsAndMessaging::{
    GetAncestor, GetWindowRect, GetWindowThreadProcessId, WindowFromPoint, GA_ROOT,
};

impl AppController {
    pub(super) fn on_input_event(&mut self, ev: AppEvent) {
        let now = Instant::now();
        match ev {
            AppEvent::Ipc(parts) => self.handle_ipc(&parts),
            AppEvent::HotkeyPressed(id) => {
                if let Some(act) = self.svc.hotkeys.id_to_action.get(&id).cloned() {
                    self.execute_hotkey_action(&act);
                }
            }
            AppEvent::BounceHotkey => {
                let act = self.svc.winkeys.as_mut().and_then(|wk| wk.take_bounce_pending());
                if let Some(act) = act {
                    self.run_winkey(&act);
                }
            }
            AppEvent::WinKeyAction(act) => self.run_winkey(&act),
            AppEvent::ClipboardUpdated => {
                // read once: the history and the "Copied" notification both use it
                let copied = crate::clipboard::read_text();
                // A picture was copied: no text beside it, or only its address (a browser's "Copy
                // image" puts the link up too). Then the picture is what's kept, not the link.
                let picture = crate::clipboard::has_image()
                    && copied.as_ref().map_or(true, |(t, secret)| !*secret && crate::clipboard::is_just_an_address(t));
                // history first, whatever the notification setting. A password (marked private by
                // the app that copied it) is kept too, but only ever shown as dots until revealed.
                if self.store.s.clip_history {
                    if picture {
                        // (not our own copy back: that one is in the list already)
                        if self.store.s.clip_images && !self.clip.ours(now) {
                            self.read_clip_image();
                        }
                    } else if let Some((text, secret)) = &copied {
                        if self.clip.history_mut().push(text.clone(), *secret, Local::now()) {
                            self.publish_shelf();
                        }
                    }
                }
                if self.store.s.ev_clipboard && self.clip.note_due(now) {
                    let summary = if picture {
                        Some(("Copied".to_string(), "Picture".to_string()))
                    } else {
                        copied_summary(&copied)
                    };
                    if let Some((title, sub)) = summary {
                        self.post_toast(copied_toast(title, sub, self.accent()));
                    }
                }
            }
            AppEvent::ClipImageReady { gen, image } => {
                // dropped when the history was cleared or turned off meanwhile
                let wanted = gen == self.clip.image_epoch() && self.store.s.clip_history && self.store.s.clip_images;
                if let (true, Some(img)) = (wanted, image) {
                    if self.clip.history_mut().push_image(img, Local::now()) {
                        self.publish_shelf();
                    }
                }
            }
            AppEvent::OutsideMouseDown { x, y } => {
                if self.shell.is_open() && !self.shell.island_hwnd.0.is_null() {
                    match self.click_target(x, y) {
                        ClickTarget::Island => {}
                        ClickTarget::Elsewhere => self.collapse(),
                        // Settings, the setup or a floating window: the island closes as for any
                        // other window, and the window clicked keeps the focus it's taking (the
                        // app from before the island doesn't get it back)
                        ClickTarget::OurWindow => {
                            self.shell.prev_foreground = HWND::default();
                            self.collapse();
                        }
                    }
                }
            }
            AppEvent::WindowTopologyChanged => self.update_topology(),
            _ => {}
        }
    }

    /// A Win-key binding (Linux-style shortcuts); some open the launcher.
    pub(crate) fn run_winkey(&mut self, act: &str) {
        let Some(wk) = &mut self.svc.winkeys else { return };
        if wk.execute(act, self.shell.island_hwnd, &self.store.s) {
            self.open_overlay("launcher");
        }
    }

    /// Where a click at (x, y) (physical px) landed, for closing the island. Near the island's
    /// content (with a margin, so a click while it morphs between page heights doesn't count) it's
    /// the island's. Settings, the setup wizard and the floating To-do / AI chat are windows of
    /// their own: a click there closes the island like one on any other app. The island's other
    /// windows don't: its right-click menu, a folder picker opened from it, the morph overlay.
    fn click_target(&self, x: i32, y: i32) -> ClickTarget {
        let hwnd = self.shell.island_hwnd;
        unsafe {
            let mut wr = RECT::default();
            if GetWindowRect(hwnd, &mut wr).is_err() {
                return ClickTarget::Island;
            }
            let dpr = (GetDpiForWindow(hwnd) as f64 / 96.0).max(1.0);
            let (ix, iy, iw, ih) = self.shell.interactive_rect;
            let left = wr.left + ((ix - 14.0) * dpr) as i32;
            let top = wr.top + ((iy - 14.0) * dpr) as i32;
            let right = left + ((iw + 28.0) * dpr) as i32;
            let bottom = top + ((ih + 42.0) * dpr) as i32;
            if x >= left && x <= right && y >= top && y <= bottom {
                return ClickTarget::Island;
            }
            let hit = WindowFromPoint(POINT { x, y });
            if hit.0.is_null() {
                return ClickTarget::Elsewhere;
            }
            let mut hit_pid = 0u32;
            GetWindowThreadProcessId(hit, Some(&mut hit_pid));
            if hit_pid != std::process::id() {
                return ClickTarget::Elsewhere;
            }
            let root = GetAncestor(hit, GA_ROOT);
            // (extensions' floating windows register as "ext:<id>")
            let ext_window = self
                .shell
                .aux_hwnds
                .iter()
                .any(|(k, h)| k.starts_with("ext:") && *h == root && self.shell.live_aux(k) == Some(root));
            if ext_window || OWN_WINDOWS_ELSEWHERE.iter().any(|k| self.shell.live_aux(k) == Some(root)) {
                ClickTarget::OurWindow
            } else {
                ClickTarget::Island
            }
        }
    }
}

/// The registered windows (`registerAuxWindow`) that are somewhere else than the island.
const OWN_WINDOWS_ELSEWHERE: [&str; 4] = ["settings", "wizard", "todo", "ai"];

enum ClickTarget {
    /// the island, or one of its own windows: it stays open
    Island,
    /// Settings, the setup, a floating window
    OurWindow,
    /// anything else
    Elsewhere,
}
