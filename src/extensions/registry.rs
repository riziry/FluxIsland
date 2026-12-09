//! Finding extensions: every folder in `%APPDATA%\FluxIsland\extensions\` and every development
//! folder the config names (`extensions:dev`), each with its manifest read and checked.

use super::manifest::{Manifest, FILE_NAME};
use std::fs;
use std::path::{Path, PathBuf};

/// One extension found on disk, loadable or not.
#[derive(Clone, Debug)]
pub struct Ext {
    pub manifest: Manifest,
    pub dir: PathBuf,
    /// from a development folder (`extensions:dev`): its files are watched and reloaded
    pub dev: bool,
    /// why it can't be loaded (empty: it can)
    pub problems: Vec<String>,
    /// installed from GitHub: from where (updates come from there)
    pub source: Option<super::install::Source>,
}

impl Ext {
    pub fn id(&self) -> &str {
        &self.manifest.id
    }

    pub fn ok(&self) -> bool {
        self.problems.is_empty()
    }

    /// A file of the extension as a URL QML can load.
    pub fn url(&self, rel: &str) -> String {
        file_url(&self.dir.join(rel))
    }
}

/// `C:\a b\x.qml` → `file:///C:/a%20b/x.qml`
pub fn file_url(p: &Path) -> String {
    let s = p.to_string_lossy().replace('\\', "/");
    let enc: String = s
        .chars()
        .map(|c| match c {
            ' ' => "%20".to_string(),
            '#' => "%23".to_string(),
            '%' => "%25".to_string(),
            '?' => "%3F".to_string(),
            c => c.to_string(),
        })
        .collect();
    if enc.starts_with('/') {
        format!("file://{}", enc)
    } else {
        format!("file:///{}", enc)
    }
}

/// Where installed extensions live.
pub fn installed_root() -> PathBuf {
    crate::app_info::data_dir().join("extensions")
}

/// One folder → an `Ext` (a folder without a readable manifest is still listed, with its problem,
/// under its folder's name).
fn read_one(dir: &Path, dev: bool) -> Ext {
    let source = if dev { None } else { super::install::source_of(dir) };
    match Manifest::read(dir) {
        Ok(manifest) => Ext { manifest, dir: dir.to_path_buf(), dev, problems: Vec::new(), source },
        Err(problems) => {
            let mut manifest = Manifest::default();
            // what's readable of it, for its row
            if let Ok(raw) = fs::read_to_string(dir.join(FILE_NAME)) {
                if let Ok(m) = serde_json::from_str::<Manifest>(raw.trim_start_matches('\u{feff}')) {
                    manifest = m;
                }
            }
            if manifest.id.is_empty() {
                manifest.id = dir.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
            }
            if manifest.name.is_empty() {
                manifest.name = manifest.id.clone();
            }
            Ext { manifest, dir: dir.to_path_buf(), dev, problems, source }
        }
    }
}

/// Every extension: the development folders first (one under development wins over an installed
/// copy with the same id), then the installed ones in name order. A second one with an id already
/// taken is listed with a problem.
pub fn scan(installed: &Path, dev: &[PathBuf]) -> Vec<Ext> {
    let mut found: Vec<Ext> = Vec::new();
    for d in dev {
        if d.join(FILE_NAME).is_file() {
            found.push(read_one(d, true));
        } else {
            let mut e = read_one(d, true);
            e.problems = vec![format!("no {} in {}", FILE_NAME, d.display())];
            found.push(e);
        }
    }
    let mut dirs: Vec<PathBuf> = fs::read_dir(installed)
        .map(|rd| rd.flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect())
        .unwrap_or_default();
    dirs.sort();
    for d in dirs {
        let e = read_one(&d, false);
        // an installed copy of one being developed: the development folder's is used
        if found.iter().any(|f| f.dev && f.ok() && f.id() == e.id()) {
            continue;
        }
        found.push(e);
    }
    let mut seen: Vec<String> = Vec::new();
    for e in &mut found {
        if e.ok() && seen.iter().any(|s| s == e.id()) {
            e.problems.push(format!("another extension already has the id `{}`", e.id()));
        }
        seen.push(e.id().to_string());
    }
    found
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ext_dir(root: &Path, folder: &str, id: &str) -> PathBuf {
        let d = root.join(folder);
        fs::create_dir_all(&d).unwrap();
        fs::write(d.join("extension.json"), format!(r#"{{ "id": "{}", "api": 1, "page": {{ "file": "Page.qml" }} }}"#, id)).unwrap();
        fs::write(d.join("Page.qml"), "import QtQuick\nItem {}").unwrap();
        d
    }

    #[test]
    fn finds_installed_and_development_extensions() {
        let root = std::env::temp_dir().join(format!("flux-ext-scan-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let inst = root.join("installed");
        ext_dir(&inst, "b-ext", "beta");
        ext_dir(&inst, "a-ext", "alpha");
        ext_dir(&inst, "dup", "alpha");
        fs::create_dir_all(inst.join("broken")).unwrap();
        let dev = ext_dir(&root.join("work"), "beta-src", "beta");
        let all = scan(&inst, &[dev.clone(), root.join("nowhere")]);
        let ids: Vec<(&str, bool, bool)> = all.iter().map(|e| (e.id(), e.dev, e.ok())).collect();
        assert_eq!(
            ids,
            vec![
                ("beta", true, true),
                ("nowhere", true, false),
                ("alpha", false, true),
                ("broken", false, false),
                ("alpha", false, false),
            ]
        );
        // the installed beta is left out for the one being developed
        assert_eq!(all[0].dir, dev);
        assert!(all[4].problems[0].contains("already has the id"));
        assert!(all[0].url("Page.qml").starts_with("file:///"));
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn file_urls_escape_what_a_url_cant_hold() {
        assert_eq!(file_url(Path::new(r"C:\My Ext\#1\P.qml")), "file:///C:/My%20Ext/%231/P.qml");
    }
}
