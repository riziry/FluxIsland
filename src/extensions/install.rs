//! Installing extensions from GitHub (`--ext install owner/repo`, Settings → Extensions →
//! Install): the repository's latest release (its .zip, checked by size and SHA-256 like the app's
//! own updates), or, without one, its default branch. A path after the repository picks an
//! extension inside it (`owner/repo/extensions/snake`, always from the branch). It's checked like
//! any extension and put in the extensions folder turned off: you turn it on (Settings asks once).
//! Updating replaces its files; removing deletes its folder. Either way its data
//! (extension-data\<id>.json) stays, for if it comes back.

use super::manifest::{Manifest, FILE_NAME};
use crate::updater;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};

/// Where an installed extension came from, kept in its folder.
pub const SOURCE_FILE: &str = ".flux-source.json";

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Source {
    /// "owner/repo"
    pub repo: String,
    /// the extension's folder in the repository ("" for the top)
    pub path: String,
    /// the branch it came from ("" = the repository's default)
    pub branch: String,
    /// "release" | "branch"
    pub from: String,
    /// the release's version, or the manifest's for a branch
    pub version: String,
    /// the branch's commit it was installed at (branch only)
    pub commit: String,
    /// turned on at least once (Settings asks before the first time)
    pub trusted: bool,
}

impl Source {
    pub fn describe(&self) -> String {
        let mut at = self.repo.clone();
        if !self.branch.is_empty() {
            at = format!("{}@{}", at, self.branch);
        }
        if !self.path.is_empty() {
            at = format!("{}/{}", at, self.path);
        }
        format!("github.com/{}", at)
    }
}

pub fn source_of(dir: &Path) -> Option<Source> {
    let raw = fs::read_to_string(dir.join(SOURCE_FILE)).ok()?;
    serde_json::from_str(&raw).ok()
}

pub fn save_source(dir: &Path, src: &Source) {
    if let Ok(json) = serde_json::to_string_pretty(src) {
        crate::store::write_atomic(&dir.join(SOURCE_FILE), json.as_bytes());
    }
}

/// What to install: "owner/repo", "owner/repo/sub/folder", a branch with `@` ("owner/repo@dev",
/// "owner/repo@dev/sub/folder"), or a github.com link to any of them (`…/tree/<branch>/sub/folder`).
#[derive(Debug, PartialEq)]
pub struct Target {
    pub repo: String,
    pub path: String,
    /// "" = the default branch
    pub branch: String,
}

pub fn parse_target(s: &str) -> Result<Target, String> {
    let mut t = s.trim().trim_end_matches('/').to_string();
    for prefix in ["https://", "http://"] {
        if let Some(rest) = t.strip_prefix(prefix) {
            t = rest.to_string();
        }
    }
    if let Some(rest) = t.strip_prefix("www.") {
        t = rest.to_string();
    }
    if let Some(rest) = t.strip_prefix("github.com/") {
        t = rest.to_string();
    }
    let parts: Vec<&str> = t.split('/').filter(|p| !p.is_empty()).collect();
    if parts.len() < 2 {
        return Err(format!("`{}` isn't a GitHub repository: owner/repo", s.trim()));
    }
    let ok = |p: &str| !p.is_empty() && p.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_' || c == '.');
    // "repo@branch"
    let (repo_part, mut branch) = match parts[1].split_once('@') {
        Some((r, b)) => (r, b.to_string()),
        None => (parts[1], String::new()),
    };
    let repo_name = repo_part.trim_end_matches(".git");
    if !ok(parts[0]) || !ok(repo_name) {
        return Err(format!("`{}` isn't a GitHub repository: owner/repo", s.trim()));
    }
    // a link into a branch: …/tree/<branch>/<path>
    let rest: &[&str] = if parts.len() >= 4 && parts[2] == "tree" {
        branch = parts[3].to_string();
        &parts[4..]
    } else {
        &parts[2..]
    };
    if !branch.is_empty() && !branch.chars().all(|c| c.is_ascii_alphanumeric() || "-_./".contains(c)) {
        return Err(format!("`{}` isn't a branch name", branch));
    }
    if rest.iter().any(|p| *p == ".." || *p == ".") {
        return Err("the path inside the repository can't go up".to_string());
    }
    Ok(Target { repo: format!("{}/{}", parts[0], repo_name), path: rest.join("/"), branch })
}

/// The folder in what was unpacked that holds the extension: `want` inside the top folder (a
/// branch zip has one, "owner-repo-<commit>"), or the one `extension.json` there is.
fn find_extension(unpacked: &Path, want: &str) -> Result<PathBuf, String> {
    let mut base = unpacked.to_path_buf();
    // a single top folder (a branch zip, or a release zip made of a folder): go in
    let entries: Vec<PathBuf> = fs::read_dir(&base).map(|rd| rd.flatten().map(|e| e.path()).collect()).unwrap_or_default();
    if entries.len() == 1 && entries[0].is_dir() && !base.join(FILE_NAME).is_file() {
        base = entries[0].clone();
    }
    if !want.is_empty() {
        let d = base.join(want);
        return if d.join(FILE_NAME).is_file() {
            Ok(d)
        } else {
            Err(format!("there's no {} in `{}`", FILE_NAME, want))
        };
    }
    if base.join(FILE_NAME).is_file() {
        return Ok(base);
    }
    // one level or two down (a repository of several extensions)
    let mut found: Vec<PathBuf> = Vec::new();
    let mut stack = vec![(base.clone(), 0)];
    while let Some((d, depth)) = stack.pop() {
        for e in fs::read_dir(&d).map(|rd| rd.flatten().collect::<Vec<_>>()).unwrap_or_default() {
            let p = e.path();
            if p.is_dir() {
                if p.join(FILE_NAME).is_file() {
                    found.push(p.clone());
                } else if depth < 1 {
                    stack.push((p, depth + 1));
                }
            }
        }
    }
    match found.len() {
        0 => Err(format!("there's no {} in it", FILE_NAME)),
        1 => Ok(found.remove(0)),
        _ => {
            let names: Vec<String> = found
                .iter()
                .filter_map(|p| p.strip_prefix(&base).ok())
                .map(|p| p.to_string_lossy().replace('\\', "/"))
                .collect();
            Err(format!("it has several extensions; name one: owner/repo/{}", names.join(", owner/repo/")))
        }
    }
}

fn copy_dir(from: &Path, to: &Path) -> std::io::Result<()> {
    fs::create_dir_all(to)?;
    for e in fs::read_dir(from)?.flatten() {
        let p = e.path();
        let dest = to.join(e.file_name());
        if p.is_dir() {
            copy_dir(&p, &dest)?;
        } else {
            fs::copy(&p, &dest)?;
        }
    }
    Ok(())
}

/// Puts the extension unpacked at `ext_dir` into `root/<id>` with its source. An extension already
/// there from the same place is replaced (an update); one from somewhere else is left alone.
/// Returns its id, and whether it was an update.
pub fn place(root: &Path, ext_dir: &Path, mut src: Source) -> Result<(String, bool), String> {
    let m = Manifest::read(ext_dir).map_err(|p| format!("it isn't an extension that can be loaded: {}", p.join("; ")))?;
    let dest = root.join(&m.id);
    // an update's old copy waits here until the new one is in (beside the extensions folder, so
    // it's never found as an extension)
    let aside = root.with_file_name("extensions-replaced").join(&m.id);
    let mut updated = false;
    if dest.exists() {
        match source_of(&dest) {
            Some(old) if old.repo.eq_ignore_ascii_case(&src.repo) && old.path == src.path => {
                // an update: still trusted if it was
                src.trusted = old.trusted;
                let _ = fs::remove_dir_all(&aside);
                let _ = fs::create_dir_all(aside.parent().unwrap_or(root));
                fs::rename(&dest, &aside).map_err(|e| format!("can't replace {}: {}", dest.display(), e))?;
                updated = true;
            }
            Some(old) => {
                return Err(format!("`{}` is already installed from {}: remove that one first", m.id, old.describe()));
            }
            None => {
                return Err(format!("an extension `{}` is already in {} (not from GitHub): remove it first", m.id, dest.display()));
            }
        }
    }
    if src.version.is_empty() {
        src.version = m.version.clone();
    }
    fs::create_dir_all(root).map_err(|e| e.to_string())?;
    if fs::rename(ext_dir, &dest).is_err() {
        if let Err(e) = copy_dir(ext_dir, &dest) {
            // the old copy goes back
            let _ = fs::remove_dir_all(&dest);
            if updated {
                let _ = fs::rename(&aside, &dest);
            }
            return Err(format!("can't copy it into {}: {}", dest.display(), e));
        }
    }
    save_source(&dest, &src);
    if updated {
        let _ = fs::remove_dir_all(&aside);
    }
    Ok((m.id, updated))
}

/// Installs (or updates) an extension from GitHub into `root`. Returns its id, version, and
/// whether it was an update.
pub fn install(root: &Path, target: &str) -> Result<(String, String, bool), String> {
    let t = parse_target(target)?;
    let work = std::env::temp_dir().join(format!(
        "FluxIsland-ext-{}-{}",
        std::process::id(),
        std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0)
    ));
    let _ = fs::remove_dir_all(&work);
    fs::create_dir_all(&work).map_err(|e| e.to_string())?;
    let res = (|| {
        let zip = work.join("package.zip");
        // a release, unless a folder or a branch was asked for (a release is a package, not the
        // repository's folders)
        let rel = if t.path.is_empty() && t.branch.is_empty() { updater::latest_release_zip(&t.repo)? } else { None };
        let mut src = Source { repo: t.repo.clone(), path: t.path.clone(), branch: t.branch.clone(), ..Default::default() };
        match rel {
            Some(r) => {
                updater::download_release_zip(&r, &zip)?;
                src.from = "release".into();
                src.version = r.version;
            }
            None => {
                src.commit = updater::latest_commit(&t.repo, &t.branch)?;
                updater::download_branch_zip(&t.repo, &t.branch, &zip)?;
                src.from = "branch".into();
            }
        }
        let unpacked = work.join("x");
        updater::unzip(&zip, &unpacked)?;
        let dir = find_extension(&unpacked, &t.path)?;
        let version = src.version.clone();
        let (id, updated) = place(root, &dir, src)?;
        let version = if version.is_empty() { source_of(&root.join(&id)).map(|s| s.version).unwrap_or_default() } else { version };
        Ok((id, version, updated))
    })();
    let _ = fs::remove_dir_all(&work);
    res
}

/// A newer version on GitHub for this source (a release's version, or the branch's new commit,
/// short), or None.
pub fn update_available(src: &Source) -> Result<Option<String>, String> {
    if src.from == "release" {
        Ok(updater::latest_release_zip(&src.repo)?
            .map(|r| r.version)
            .filter(|v| updater::is_newer(v, &src.version)))
    } else {
        let now = updater::latest_commit(&src.repo, &src.branch)?;
        Ok((!now.is_empty() && !src.commit.is_empty() && now != src.commit).then(|| now.chars().take(7).collect()))
    }
}

/// Removes an installed extension's folder (its data stays).
pub fn remove(dir: &Path) -> Result<(), String> {
    fs::remove_dir_all(dir).map_err(|e| format!("can't remove {}: {}", dir.display(), e))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn targets_read_as_owner_repo_and_a_folder() {
        assert_eq!(parse_target("riziry/snake").unwrap(), Target { repo: "riziry/snake".into(), path: "".into(), branch: "".into() });
        assert_eq!(
            parse_target("https://github.com/riziry/FluxIsland/tree/dev-x/extensions/examples/snake/").unwrap(),
            Target { repo: "riziry/FluxIsland".into(), path: "extensions/examples/snake".into(), branch: "dev-x".into() }
        );
        assert_eq!(
            parse_target("riziry/FluxIsland@Full-Customizable-Extention-per-Page/extensions/examples/snake").unwrap(),
            Target {
                repo: "riziry/FluxIsland".into(),
                path: "extensions/examples/snake".into(),
                branch: "Full-Customizable-Extention-per-Page".into()
            }
        );
        assert!(parse_target("a/b@bad branch").is_err());
        assert_eq!(parse_target("github.com/a/b.git").unwrap().repo, "a/b");
        assert_eq!(parse_target("a/b/exts/one").unwrap().path, "exts/one");
        assert!(parse_target("snake").is_err());
        assert!(parse_target("a/b/../c").is_err());
        assert!(parse_target("a b/c").is_err());
    }

    fn ext(dir: &Path, id: &str) {
        fs::create_dir_all(dir).unwrap();
        fs::write(dir.join(FILE_NAME), format!(r#"{{ "id": "{}", "version": "1.2.0", "api": 1, "page": {{ "file": "P.qml" }} }}"#, id)).unwrap();
        fs::write(dir.join("P.qml"), "import QtQuick\nItem {}").unwrap();
    }

    #[test]
    fn unpacked_extensions_are_found_placed_updated_and_kept_apart() {
        let root = std::env::temp_dir().join(format!("flux-ext-install-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        // a branch zip: one top folder, an extension inside a subfolder, another beside it
        let unpacked = root.join("x");
        ext(&unpacked.join("owner-repo-abc123").join("exts").join("one"), "one");
        ext(&unpacked.join("owner-repo-abc123").join("exts").join("two"), "two");
        assert!(find_extension(&unpacked, "").unwrap_err().contains("several extensions"));
        let one = find_extension(&unpacked, "exts/one").unwrap();
        assert!(find_extension(&unpacked, "exts/none").is_err());

        let installed = root.join("installed");
        let src = Source { repo: "owner/repo".into(), path: "exts/one".into(), from: "branch".into(), commit: "abc".into(), ..Default::default() };
        let (id, updated) = place(&installed, &one, src.clone()).unwrap();
        assert_eq!((id.as_str(), updated), ("one", false));
        let kept = source_of(&installed.join("one")).unwrap();
        assert_eq!((kept.version.as_str(), kept.trusted), ("1.2.0", false));
        // trusted once turned on; an update from the same place keeps that
        save_source(&installed.join("one"), &Source { trusted: true, ..kept });
        let again = root.join("again");
        ext(&again, "one");
        let (_, updated) = place(&installed, &again, src).unwrap();
        assert!(updated);
        assert!(source_of(&installed.join("one")).unwrap().trusted);
        // from somewhere else: left alone
        let other = root.join("other");
        ext(&other, "one");
        let err = place(&installed, &other, Source { repo: "someone/else".into(), ..Default::default() }).unwrap_err();
        assert!(err.contains("already installed from github.com/owner/repo/exts/one"), "{}", err);
        // not from GitHub at all: left alone too
        ext(&installed.join("local"), "local");
        let mine = root.join("mine");
        ext(&mine, "local");
        assert!(place(&installed, &mine, Source { repo: "a/b".into(), ..Default::default() }).unwrap_err().contains("not from GitHub"));
        remove(&installed.join("one")).unwrap();
        assert!(!installed.join("one").exists());
        let _ = fs::remove_dir_all(&root);
    }

    /// A real install from GitHub (needs the network): this repository's Snake example.
    /// `cargo test live_install_from_github -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn live_install_from_github() {
        let root = std::env::temp_dir().join(format!("flux-ext-live-install-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let target = std::env::var("FLUX_EXT_TARGET").unwrap_or_else(|_| "riziry/FluxIsland/extensions/examples/snake".into());
        match install(&root, &target) {
            Ok((id, version, updated)) => {
                println!("installed {} {} (update: {})", id, version, updated);
                let src = source_of(&root.join(&id)).unwrap();
                println!("source: {:?}", src);
                println!("update available: {:?}", update_available(&src));
            }
            Err(e) => println!("install failed: {}", e),
        }
        let _ = fs::remove_dir_all(&root);
    }
}
