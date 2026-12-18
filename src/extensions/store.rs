//! What an extension keeps between runs (`ext.store` in QML): one JSON object per extension in
//! `%APPDATA%\FluxIsland\extension-data\<id>.json`, written whole and atomically.

use crate::store::{read_data_json, write_atomic};
use serde_json::{Map, Value};
use std::path::{Path, PathBuf};

/// The most an extension keeps unless its manifest says otherwise (`data.max_kb`, up to 4 MB):
/// its file stays small enough to write whole on every change.
pub const MAX_BYTES: usize = 256 * 1024;

pub fn data_root() -> PathBuf {
    crate::app_info::data_dir().join("extension-data")
}

fn file(root: &Path, id: &str) -> PathBuf {
    root.join(format!("{}.json", id))
}

pub fn load(root: &Path, id: &str) -> Map<String, Value> {
    read_data_json::<Map<String, Value>>(&file(root, id)).unwrap_or_default()
}

/// Writes it (an empty one removes the file). False when it's over `max_bytes`.
pub fn save(root: &Path, id: &str, data: &Map<String, Value>, max_bytes: usize) -> bool {
    let path = file(root, id);
    if data.is_empty() {
        let _ = std::fs::remove_file(&path);
        return true;
    }
    let Ok(json) = serde_json::to_string(data) else { return false };
    if json.len() > max_bytes {
        return false;
    }
    write_atomic(&path, json.as_bytes());
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_and_forgets_an_extensions_data() {
        let root = std::env::temp_dir().join(format!("flux-ext-store-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let mut m = Map::new();
        m.insert("best".into(), Value::from(42));
        assert!(save(&root, "snake", &m, MAX_BYTES));
        assert_eq!(load(&root, "snake").get("best"), Some(&Value::from(42)));
        assert!(load(&root, "other").is_empty());
        m.insert("big".into(), Value::String("x".repeat(MAX_BYTES)));
        assert!(!save(&root, "snake", &m, MAX_BYTES), "too big to keep");
        assert!(save(&root, "snake", &m, MAX_BYTES * 2), "unless its manifest allows more");
        m.remove("big");
        assert!(save(&root, "snake", &m, MAX_BYTES));
        assert_eq!(load(&root, "snake").len(), 1, "the last good copy stays");
        assert!(save(&root, "snake", &Map::new(), MAX_BYTES));
        assert!(!file(&root, "snake").exists());
        let _ = std::fs::remove_dir_all(&root);
    }
}
