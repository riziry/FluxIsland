//! Development folders (`extensions:dev`): a saved file in one reloads that extension, so you see
//! your change as you make it.
//!
//! A small thread looks at the folders' files twice a second (the way the config file's watcher
//! does: it works for every editor). It runs only while a development folder is loaded, and stops
//! when the last one goes: people who don't write extensions pay nothing for it.

use crate::services::{AppEvent, EventSink};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, SystemTime};

/// The files of one folder (its QML, JavaScript, JSON and pictures, sub-folders too) → their stamps.
fn stamps_of(dir: &Path) -> HashMap<PathBuf, Option<SystemTime>> {
    let mut out = HashMap::new();
    let mut stack = vec![dir.to_path_buf()];
    let mut seen = 0;
    while let Some(d) = stack.pop() {
        let Ok(rd) = fs::read_dir(&d) else { continue };
        for e in rd.flatten() {
            let p = e.path();
            seen += 1;
            if seen > 2000 {
                return out; // not an extension's folder (a whole drive?): don't walk it all
            }
            if p.is_dir() {
                let name = p.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
                if !name.starts_with('.') && name != "node_modules" && name != "target" {
                    stack.push(p);
                }
            } else {
                let ext = p.extension().map(|x| x.to_string_lossy().to_lowercase()).unwrap_or_default();
                if matches!(ext.as_str(), "qml" | "js" | "mjs" | "json" | "png" | "jpg" | "svg" | "qmldir") {
                    let st = e.metadata().and_then(|m| m.modified()).ok();
                    out.insert(p, st);
                }
            }
        }
    }
    out
}

#[derive(Default)]
pub struct DevWatch {
    /// extension id → its folder and its files as last seen
    folders: Vec<(String, PathBuf, HashMap<PathBuf, Option<SystemTime>>)>,
    running: bool,
}

impl DevWatch {
    /// The folders to watch now (an empty list: nothing to watch, the thread ends).
    pub fn set(&mut self, folders: Vec<(String, PathBuf)>) {
        self.folders = folders
            .into_iter()
            .map(|(id, dir)| {
                let st = stamps_of(&dir);
                (id, dir, st)
            })
            .collect();
    }

    /// The extensions whose files changed since last seen.
    fn poll(&mut self) -> Vec<String> {
        let mut out = Vec::new();
        for (id, dir, stamps) in &mut self.folders {
            let now = stamps_of(dir);
            if &now != stamps {
                *stamps = now;
                out.push(id.clone());
            }
        }
        out
    }
}

/// Watches `list`'s folders while it has any. Call again after `set` (a thread already running
/// carries on).
pub fn ensure_running(list: &Arc<Mutex<DevWatch>>, sink: &EventSink) {
    {
        let Ok(mut w) = list.lock() else { return };
        if w.running || w.folders.is_empty() {
            return;
        }
        w.running = true;
    }
    let list = list.clone();
    let sink = sink.clone();
    let _ = thread::Builder::new().name("ext-watch".into()).spawn(move || loop {
        thread::sleep(Duration::from_millis(500));
        let changed = {
            let Ok(mut w) = list.lock() else { return };
            if w.folders.is_empty() {
                w.running = false;
                return;
            }
            w.poll()
        };
        if !changed.is_empty() {
            // an editor writes in a few steps: let the files settle, then take what else changed
            thread::sleep(Duration::from_millis(150));
            let mut all = changed;
            if let Ok(mut w) = list.lock() {
                for id in w.poll() {
                    if !all.contains(&id) {
                        all.push(id);
                    }
                }
            }
            sink.send(AppEvent::ExtensionFilesChanged(all));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_saved_file_is_seen_once() {
        let dir = std::env::temp_dir().join(format!("flux-ext-watch-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(dir.join("parts")).unwrap();
        fs::write(dir.join("Page.qml"), "a").unwrap();
        fs::write(dir.join("parts").join("Board.qml"), "b").unwrap();
        fs::write(dir.join("notes.txt"), "not watched").unwrap();
        let mut w = DevWatch::default();
        w.set(vec![("demo".into(), dir.clone())]);
        assert!(w.poll().is_empty());
        let later = SystemTime::now() + Duration::from_secs(5);
        fs::File::options().write(true).open(dir.join("parts").join("Board.qml")).unwrap().set_modified(later).unwrap();
        assert_eq!(w.poll(), vec!["demo".to_string()]);
        assert!(w.poll().is_empty());
        // a new file counts too; a file of a kind it doesn't watch doesn't
        fs::write(dir.join("Extra.qml"), "c").unwrap();
        assert_eq!(w.poll().len(), 1);
        fs::File::options().write(true).open(dir.join("notes.txt")).unwrap().set_modified(later).unwrap();
        assert!(w.poll().is_empty());
        let _ = fs::remove_dir_all(&dir);
    }
}
