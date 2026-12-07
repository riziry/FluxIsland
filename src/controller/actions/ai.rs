//! AI chat page.

use super::*;
use crate::ai::save_image_file;
use crate::dragdrop::pick_images_dialog;
use crate::launcher::shell_open;
use crate::store::protect;

const PROVIDERS: [&str; 3] = ["claude", "gemini", "gpt"];

impl AppController {
    pub(super) fn act_ai(&mut self, action: &str, payload: Value) {
        match action {
            "ai:setProvider" => {
                let p = val_str(&payload);
                if PROVIDERS.contains(&p.as_str()) {
                    self.store.s.ai_provider = p.clone();
                    self.store.save_settings();
                    self.ai.clear_error();
                    self.ai.fetch_models(&p, &self.store.s);
                    self.push_ai();
                    self.push_settings();
                }
            }
            "ai:cycleMethod" => {
                let next = match self.store.s.ai_method.as_str() {
                    "auto" => "cli",
                    "cli" => "key",
                    _ => "auto",
                };
                self.set_ai_method(next.to_string());
            }
            "ai:setMethod" => {
                let m = val_str(&payload);
                if ["auto", "cli", "key"].contains(&m.as_str()) {
                    self.set_ai_method(m);
                }
            }
            "ai:setModel" => {
                let m = val_str(&payload).trim().to_string();
                let p = self.store.s.ai_provider.clone();
                if m.is_empty() {
                    self.store.s.ai_models.remove(&p);
                } else {
                    self.store.s.ai_models.insert(p, m);
                }
                self.store.save_settings();
                self.push_ai();
            }
            "ai:fetchModels" => self.ai.fetch_models(&self.store.s.ai_provider, &self.store.s),
            "ai:fetchUsage" => self.ai.fetch_usage(&self.store.s.ai_provider, &self.store.s),
            "ai:toggleBig" => {
                self.ai.toggle_big();
                self.push_island();
            }
            "ai:newChat" => {
                self.ai.new_chat();
                self.push_ai();
            }
            "ai:send" => {
                let text = val_str(&payload).trim().to_string();
                if self.ai.send(text, &self.store.s) {
                    self.push_ai();
                }
            }
            // the error banner's close button
            "ai:clearError" => {
                self.ai.clear_error();
                self.push_ai();
            }
            "ai:cancel" => {
                self.ai.cancel();
                self.push_ai();
            }
            "ai:signIn" => {
                let mut p = val_str(&payload);
                if p.is_empty() {
                    p = self.store.s.ai_provider.clone();
                }
                if self.store.s.ai_method == "key" {
                    self.open_settings(Some("ai"));
                } else {
                    self.ai.sign_in(&p, &self.store.s);
                }
            }
            "ai:updateCli" => self.ai.update_cli(&val_str(&payload), &self.store.s),
            "ai:setApiKey" => {
                let prov = payload.get("provider").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let key = payload.get("key").and_then(|v| v.as_str()).unwrap_or("").trim().to_string();
                if PROVIDERS.contains(&prov.as_str()) {
                    if key.is_empty() {
                        self.store.s.ai_keys.remove(&prov);
                    } else {
                        self.store.s.ai_keys.insert(prov.clone(), protect(&key));
                    }
                    self.store.save_settings();
                    self.ai.refresh_status(&self.store.s);
                    self.push_ai();
                    self.push_settings();
                }
            }
            "ai:pickImages" => {
                // owned by the window the chat is in, so the dialog opens over it
                let owner = if self.store.s.ai_float {
                    self.shell.aux_hwnds.get("ai").copied().unwrap_or(self.shell.island_hwnd)
                } else {
                    self.shell.island_hwnd
                };
                let files = pick_images_dialog(owner);
                self.ai.attach(files, save_image_file);
                self.push_ai();
            }
            "ai:removeImage" => {
                let idx = val_i64(&payload, -1) as usize;
                if self.ai.remove_image(idx) {
                    self.push_ai();
                }
            }
            "ai:checkStatus" => {
                if self.ai.begin_status_check(&self.store.s) {
                    self.push_ai();
                }
            }
            // Pop the chat out into its own always-on-top window (true) or bring it back (false).
            // No payload toggles; {value: false, open: true} docks it and opens the island on it.
            "ai:float" => {
                let on = match payload.get("value") {
                    Some(Value::Bool(b)) => *b,
                    _ => match payload {
                        Value::Bool(b) => b,
                        _ => !self.store.s.ai_float,
                    },
                };
                let open = payload.get("open").and_then(|v| v.as_bool()).unwrap_or(false);
                self.set_ai_float(on);
                if !on && open {
                    self.expand(Some("ai"), true);
                }
            }
            // The window was moved / resized (sent once it settles): remember it, debounced write.
            "ai:floatGeom" => {
                use super::todo::geom;
                let s = &mut self.store.s;
                s.ai_float_x = geom(&payload, "x", s.ai_float_x);
                s.ai_float_y = geom(&payload, "y", s.ai_float_y);
                s.ai_float_w = geom(&payload, "w", s.ai_float_w).clamp(300, 1200);
                s.ai_float_h = geom(&payload, "h", s.ai_float_h).clamp(320, 1400);
                self.save_soon(400);
            }
            // Tucked into an edge tab (or the tab was slid along the edge): {edge, x, y}. The window
            // already shows it; just remember it (debounced write, no re-push).
            "ai:tuck" => {
                use super::todo::geom;
                let s = &mut self.store.s;
                s.ai_tucked = true;
                s.ai_tuck_edge = geom(&payload, "edge", s.ai_tuck_edge).clamp(0, 1);
                s.ai_tuck_x = geom(&payload, "x", s.ai_tuck_x);
                s.ai_tuck_y = geom(&payload, "y", s.ai_tuck_y);
                self.save_soon(400);
            }
            "ai:untuck" => {
                self.store.s.ai_tucked = false;
                self.save_soon(400);
            }
            // Files dropped on the floating window: the images join the next message.
            "ai:attachPaths" => {
                let paths: Vec<String> = payload
                    .get("paths")
                    .and_then(|v| v.as_array())
                    .map(|a| a.iter().filter_map(|i| i.as_str()).map(super::island::dropped_path).filter(|p| !p.is_empty()).collect())
                    .unwrap_or_default();
                let imgs: Vec<String> = paths.into_iter().filter(|p| crate::ai::is_image_file(p)).collect();
                if !imgs.is_empty() {
                    self.ai.attach(imgs, save_image_file);
                    self.push_ai();
                }
            }
            "ai:openUrl" => {
                let u = val_str(&payload);
                if !u.is_empty() {
                    shell_open(&u);
                }
            }
            _ => {}
        }
    }

    fn set_ai_float(&mut self, on: bool) {
        if on != self.store.s.ai_float {
            self.store.s.ai_float = on;
            // popping it out always opens the chat itself, never a leftover edge tab
            self.store.s.ai_tucked = false;
            self.store.save_settings();
            // windows first: the window reads this flag as it is created by the settings push
            self.windows.set_ai_float_from_island(on);
            self.push_windows();
            self.push_settings();
        }
        if on && self.shell.page == "ai" {
            // the chat just moved out: the island closes on it (and drops the page until the window
            // docks back)
            self.collapse();
        }
        if on {
            self.ai.ensure_models(&self.store.s);
            self.push_ai();
        }
        self.push_island();
    }

    /// "auto" | "cli" | "key": how the chat signs in (fresh models for it).
    fn set_ai_method(&mut self, m: String) {
        self.store.s.ai_method = m;
        self.store.save_settings();
        self.ai.fetch_models(&self.store.s.ai_provider, &self.store.s);
        self.push_ai();
        self.push_settings();
    }
}
