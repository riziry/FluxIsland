//! Reading JSON, writing files atomically, wide strings for Win32.

use super::*;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;

pub fn strip_bom(s: &str) -> &str {
    s.trim_start_matches('\u{feff}')
}

/// For files the app only reads. A file the app also writes back goes through `read_data_json`.
pub fn read_json<T: for<'de> Deserialize<'de>>(path: &Path) -> Option<T> {
    let raw = fs::read_to_string(path).ok()?;
    match serde_json::from_str::<T>(strip_bom(&raw)) {
        Ok(v) => Some(v),
        Err(e) => {
            log_write(&format!("json parse {}: {}", path.display(), e));
            None
        }
    }
}

/// A data file that was there but couldn't be read, moved aside so that no later save could
/// overwrite what was in it.
#[derive(Clone, Debug)]
pub struct KeptAside {
    /// its name (`todos.json`)
    pub file: String,
    /// where its content is now (`todos.bad-20261218-153000.json`, next to it)
    pub aside: PathBuf,
}

static KEPT_ASIDE: Mutex<Vec<KeptAside>> = Mutex::new(Vec::new());
static ANY_KEPT_ASIDE: AtomicBool = AtomicBool::new(false);

/// What reading a data file found.
enum Loaded<T> {
    /// no file, or nothing in it
    Nothing,
    Read(T),
    /// there but unreadable: moved (or copied) to this path
    KeptAside(PathBuf),
    /// there but unreadable, and it couldn't be moved or copied either (logged)
    Unreadable,
}

/// Reads a JSON file the app also writes (to-dos, settings, the calendar …). If the file is there
/// but can't be read (a hand edit gone wrong, a file cut short), it is first moved aside to
/// `<name>.bad-<yyyymmdd-hhmmss>.json` next to it. The next save then starts a new file instead of
/// overwriting what was in it. `None` then, as for no file; `take_kept_aside` has it for the note.
pub fn read_data_json<T: for<'de> Deserialize<'de>>(path: &Path) -> Option<T> {
    match load_data_json(path) {
        Loaded::Read(v) => Some(v),
        Loaded::Nothing | Loaded::Unreadable => None,
        Loaded::KeptAside(aside) => {
            let file = path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
            if let Ok(mut kept) = KEPT_ASIDE.lock() {
                kept.push(KeptAside { file, aside });
            }
            ANY_KEPT_ASIDE.store(true, Ordering::Release);
            None
        }
    }
}

/// The data files kept aside since the last call (an atomic read when there are none: the
/// controller asks every tick, so a file read later, an extension's data, is told about too).
pub fn take_kept_aside() -> Vec<KeptAside> {
    if !ANY_KEPT_ASIDE.load(Ordering::Acquire) || !ANY_KEPT_ASIDE.swap(false, Ordering::AcqRel) {
        return Vec::new();
    }
    KEPT_ASIDE.lock().map(|mut k| std::mem::take(&mut *k)).unwrap_or_default()
}

fn load_data_json<T: for<'de> Deserialize<'de>>(path: &Path) -> Loaded<T> {
    let mut tries = 0;
    let raw = loop {
        match fs::read(path) {
            Ok(raw) => break raw,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Loaded::Nothing,
            // held by another program for a moment (a backup or sync tool): try again
            Err(_) if tries < 3 => {
                tries += 1;
                std::thread::sleep(std::time::Duration::from_millis(100));
            }
            Err(e) => {
                log_write(&format!("can't read {}: {}", path.display(), e));
                return keep_aside(path);
            }
        }
    };
    let Ok(text) = String::from_utf8(raw) else {
        log_write(&format!("can't read {}: not UTF-8 text", path.display()));
        return keep_aside(path);
    };
    let text = strip_bom(&text);
    if text.trim().is_empty() {
        return Loaded::Nothing;
    }
    match serde_json::from_str::<T>(text) {
        Ok(v) => Loaded::Read(v),
        Err(e) => {
            log_write(&format!("json parse {}: {}", path.display(), e));
            keep_aside(path)
        }
    }
}

/// Moves an unreadable data file out of the way (copies it when it can't be moved).
fn keep_aside<T>(path: &Path) -> Loaded<T> {
    let stem = path.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
    let ext = path.extension().map(|e| e.to_string_lossy().into_owned()).unwrap_or_else(|| "json".into());
    let stamp = Local::now().format("%Y%m%d-%H%M%S").to_string();
    let mut aside = path.with_file_name(format!("{}.bad-{}.{}", stem, stamp, ext));
    let mut n = 2;
    while aside.exists() {
        aside = path.with_file_name(format!("{}.bad-{}-{}.{}", stem, stamp, n, ext));
        n += 1;
    }
    if fs::rename(path, &aside).is_ok() || fs::copy(path, &aside).is_ok() {
        log_write(&format!("kept unreadable {} as {}", path.display(), aside.display()));
        Loaded::KeptAside(aside)
    } else {
        log_write(&format!("couldn't keep unreadable {} aside: the next save replaces it", path.display()));
        Loaded::Unreadable
    }
}

pub fn write_atomic(path: &Path, data: &[u8]) {
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = path.with_extension("json.tmp");
    if fs::write(&tmp, data).is_err() {
        return;
    }
    unsafe {
        let src = to_wide(&tmp);
        let dst = to_wide(path);
        if MoveFileExW(
            PCWSTR(src.as_ptr()),
            PCWSTR(dst.as_ptr()),
            MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
        )
        .is_err()
        {
            let _ = fs::rename(&tmp, path);
        }
    }
}

pub fn to_wide(p: &Path) -> Vec<u16> {
    p.as_os_str().encode_wide().chain(std::iter::once(0)).collect()
}

pub fn to_wide_str(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("flux-data-json-{}-{}", std::process::id(), name));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn an_unreadable_data_file_is_kept_aside_not_overwritten() {
        let dir = scratch("broken");
        let path = dir.join("todos.json");
        let broken = br#"[{"Text": "pay rent", "Created": 6.39E+17"#;
        fs::write(&path, broken).unwrap();

        let Loaded::KeptAside(aside) = load_data_json::<Vec<Value>>(&path) else { panic!("not kept aside") };
        assert!(!path.exists(), "the broken file is out of the way of the next save");
        assert_eq!(fs::read(&aside).unwrap(), broken, "what was in it is all there");
        let name = aside.file_name().unwrap().to_string_lossy().into_owned();
        assert!(name.starts_with("todos.bad-") && name.ends_with(".json"), "{}", name);

        // broken again in the same second: a name of its own, the first copy stays
        fs::write(&path, b"{").unwrap();
        let Loaded::KeptAside(again) = load_data_json::<Vec<Value>>(&path) else { panic!("not kept aside") };
        assert_ne!(again, aside);
        assert_eq!(fs::read(&aside).unwrap(), broken);

        // the public reader says "nothing" and keeps the note for the controller
        fs::write(&path, b"not json").unwrap();
        assert!(read_data_json::<Vec<Value>>(&path).is_none());
        let kept = take_kept_aside();
        assert!(kept.iter().any(|k| k.file == "todos.json" && k.aside.parent() == Some(dir.as_path())));
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn text_that_isnt_utf8_is_kept_aside_too() {
        let dir = scratch("latin1");
        let path = dir.join("schedule.json");
        fs::write(&path, b"{\"Items\": [\"caf\xe9\"]}").unwrap();
        assert!(matches!(load_data_json::<Value>(&path), Loaded::KeptAside(_)));
        assert!(!path.exists());
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn missing_empty_and_good_files_are_left_alone() {
        let dir = scratch("fine");
        let path = dir.join("settings.json");
        assert!(matches!(load_data_json::<Value>(&path), Loaded::Nothing));
        assert!(!path.exists());

        fs::write(&path, " \r\n").unwrap();
        assert!(matches!(load_data_json::<Value>(&path), Loaded::Nothing));
        assert!(path.exists());

        fs::write(&path, "\u{feff}{\"SetupDone\": true}").unwrap();
        let Loaded::Read(v) = load_data_json::<Value>(&path) else { panic!("not read") };
        assert_eq!(v["SetupDone"], Value::Bool(true));
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 1, "nothing set aside");
        let _ = fs::remove_dir_all(&dir);
    }
}

