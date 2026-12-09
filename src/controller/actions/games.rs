//! Games page.

use super::*;

/// A Qt key code as the Windows virtual key the games read (0 = not a game key).
fn qt_key_to_vk(qt_key: i32) -> u32 {
    match qt_key {
        0x01000012 => 0x25,              // Key_Left
        0x01000013 => 0x26,              // Key_Up
        0x01000014 => 0x27,              // Key_Right
        0x01000015 => 0x28,              // Key_Down
        0x01000004 | 0x01000005 => 0x0D, // Return / Enter
        0x20 => 0x20,                    // Space
        0x01000003 => 0x08,              // Backspace
        0x01000007 => 0x2E,              // Delete
        0x01000020 => 0x10,              // Shift
        0x30..=0x39 => qt_key as u32,    // '0'..'9'
        0x41..=0x5A => qt_key as u32,    // 'A'..'Z'
        _ => 0,
    }
}

impl AppController {
    pub(super) fn act_games(&mut self, action: &str, payload: Value, now: Instant) {
        match action {
            "game:action" => {
                let id = payload
                    .get("id")
                    .and_then(|v| v.as_str())
                    .map(String::from)
                    .unwrap_or_else(|| val_str(&payload));
                // an extension's game: its manifest says how tall the page is
                if let Some(key) = id.strip_prefix("open:").filter(|k| k.starts_with("ext:")) {
                    self.open_extension_game(key);
                    return;
                }
                let right = payload.get("right").and_then(|v| v.as_bool()).unwrap_or(false);
                let prev_best = self.store.s.game_best.clone();
                if self.games.on_action(&id, right, now, &self.sink, &mut self.store.s) {
                    if self.store.s.game_best != prev_best {
                        self.store.save_settings();
                    }
                    self.push_games();
                    self.push_island();
                }
            }
            // an extension's game ended a round: { score, title, sub }
            "game:extOver" => {
                let score = payload.get("score").and_then(|v| v.as_f64()).unwrap_or(0.0).round() as i32;
                let title = payload.get("title").and_then(|v| v.as_str()).unwrap_or("");
                let sub = payload.get("sub").and_then(|v| v.as_str()).unwrap_or("");
                let prev_best = self.store.s.game_best.clone();
                self.games.external_over(score, title, sub, &mut self.store.s);
                if self.store.s.game_best != prev_best {
                    self.store.save_settings();
                    self.push_extensions();
                }
                self.push_games();
            }
            "game:key" => {
                let vk = qt_key_to_vk(val_i64(&payload, 0) as i32);
                if vk == 0 {
                    return;
                }
                let prev_best = self.store.s.game_best.clone();
                if self.games.on_key(vk, now, &self.sink, &mut self.store.s) {
                    if self.store.s.game_best != prev_best {
                        self.store.save_settings();
                    }
                    self.push_games();
                }
            }
            _ => {}
        }
    }
}
