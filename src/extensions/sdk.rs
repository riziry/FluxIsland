//! Editor support: the `Flux` module as files on disk, for an editor's QML language server
//! (qmlls: completion, go to definition, checks) while you write an extension. The island itself
//! never reads these: it has the module built in.
//!
//! `--ext sdk` writes them to `%APPDATA%\FluxIsland\sdk` (again whenever this build's are newer);
//! `--ext sdk <folder>` also puts a `.qmlls.ini` in that extension's folder pointing at them. A new
//! extension (`--ext new`, Settings → Extensions → New) gets that file by itself.
//!
//! ```text
//! sdk\VERSION                     the app version they came from
//! sdk\README.txt
//! sdk\qml\sdk\Flux\…               the module (import path: sdk\qml\sdk)
//! sdk\qml\components\…             the island's components the module names (../../components/X.qml)
//! ```

use std::fs;
use std::path::{Path, PathBuf};

include!(concat!(env!("OUT_DIR"), "/sdk_files.rs"));

const README: &str = "These are the Flux SDK's QML files (`import Flux`), for your editor's QML language server
(qmlls): completion and go to definition while you write an extension. The island doesn't use
them: it has its own copy built in. They're written again when the island is updated.

Point your editor at the import path qml\\sdk in this folder. A `.qmlls.ini` in your
extension's folder does it for qmlls (new extensions get one; `FluxIsland.exe --ext sdk <folder>`
writes one):

    [General]
    importPaths=\"<this folder>/qml/sdk\"
    no-cmake-calls=true

The public names are in qml/sdk/Flux/qmldir. The files in qml/components are the island's own,
behind those names: they may change from one version to the next, the names won't.
Guide: docs/extensions/ in the repository.
";

/// Where `--ext sdk` writes them: `%APPDATA%\FluxIsland\sdk`.
pub fn default_dir() -> PathBuf {
    crate::app_info::data_dir().join("sdk")
}

/// The import path for an editor, under `dir`.
pub fn import_path(dir: &Path) -> PathBuf {
    dir.join("qml").join("sdk")
}

/// Writes the SDK into `dir` (unless the same version is there already, `force` aside). The
/// import path for an editor.
pub fn write(dir: &Path, force: bool) -> Result<PathBuf, String> {
    let version = env!("CARGO_PKG_VERSION");
    let stamp = dir.join("VERSION");
    let same = fs::read_to_string(&stamp).map(|v| v.trim() == version).unwrap_or(false);
    if !same || force {
        // what an older version had goes first (a component that was taken out mustn't linger)
        let _ = fs::remove_dir_all(dir.join("qml"));
        for (rel, text) in SDK_FILES {
            let out = dir.join(rel.replace('/', "\\"));
            if let Some(parent) = out.parent() {
                fs::create_dir_all(parent).map_err(|e| format!("can't make {}: {}", parent.display(), e))?;
            }
            fs::write(&out, text).map_err(|e| format!("can't write {}: {}", out.display(), e))?;
        }
        fs::write(dir.join("README.txt"), README).map_err(|e| e.to_string())?;
        fs::write(&stamp, version).map_err(|e| e.to_string())?;
    }
    Ok(import_path(dir))
}

/// What goes in an extension folder's `.qmlls.ini`.
pub fn qmlls_ini(import: &Path) -> String {
    // (forward slashes: the file is read by Qt)
    format!(
        "[General]\nimportPaths=\"{}\"\nno-cmake-calls=true\n",
        import.to_string_lossy().replace('\\', "/")
    )
}

/// The SDK written to its usual place, and `.qmlls.ini` in `ext_dir` pointing at it. The import
/// path.
pub fn set_up_folder(ext_dir: &Path) -> Result<PathBuf, String> {
    let import = write(&default_dir(), false)?;
    fs::write(ext_dir.join(".qmlls.ini"), qmlls_ini(&import)).map_err(|e| format!("can't write .qmlls.ini: {}", e))?;
    Ok(import)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sdk_has_the_module_and_every_file_it_names() {
        let names: Vec<&str> = SDK_FILES.iter().map(|(n, _)| *n).collect();
        let qmldir = SDK_FILES.iter().find(|(n, _)| *n == "qml/sdk/Flux/qmldir").expect("the module's qmldir").1;
        for line in qmldir.lines().filter(|l| !l.trim().is_empty() && !l.starts_with('#') && !l.starts_with("module")) {
            let file = line.split_whitespace().last().unwrap();
            // qml/sdk/Flux/<file>, resolved
            let mut parts: Vec<&str> = vec!["qml", "sdk", "Flux"];
            for p in file.split('/') {
                if p == ".." {
                    parts.pop();
                } else {
                    parts.push(p);
                }
            }
            let path = parts.join("/");
            assert!(names.contains(&path.as_str()), "{} names {}, which isn't in the SDK", line, path);
        }
    }

    #[test]
    fn written_once_per_version_with_a_qmlls_file() {
        let root = std::env::temp_dir().join(format!("flux-sdk-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let import = write(&root, false).unwrap();
        assert!(import.join("Flux").join("qmldir").is_file());
        assert!(root.join("qml").join("components").join("Motion.qml").is_file());
        // the same version: left alone
        fs::write(root.join("qml").join("mine.txt"), "x").unwrap();
        write(&root, false).unwrap();
        assert!(root.join("qml").join("mine.txt").is_file());
        // forced: written afresh
        write(&root, true).unwrap();
        assert!(!root.join("qml").join("mine.txt").exists());
        let ini = qmlls_ini(&import);
        assert!(ini.contains("importPaths=") && !ini.contains('\\'));
        let _ = fs::remove_dir_all(&root);
    }
}
