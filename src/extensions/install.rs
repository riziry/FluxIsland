//! Installing extensions from GitHub (`--ext install owner/repo`, Settings → Extensions →
//! Install): the repository's latest release (its .zip, checked by size and SHA-256 like the app's
//! own updates), or, without one, its default branch. A path after the repository picks an
//! extension inside it (`owner/repo/extensions/snake`, always from the branch). Or from a folder
//! on your PC (`--ext import <folder>`, Settings → Extensions → Import): copied, so what's read is
//! what goes in.
//!
//! Nothing is installed before you've seen what it can do: `fetch` (or `import`) puts it in a
//! folder of its own and reads it (`review`), Settings (or `--ext install`) shows what it found,
//! and then `commit` puts it in the extensions folder, trusted, or `discard` throws the copy away.
//! An update of one you trusted goes straight in unless it can do something the old copy couldn't
//! (importing the same folder again is an update).
//! Updating replaces its files; removing deletes its folder. Either way its data
//! (extension-data\<id>.json) stays, for if it comes back.

use super::manifest::{Manifest, FILE_NAME};
use super::review::{self, Access};
use crate::updater;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};

/// Where an installed extension came from, kept in its folder.
pub const SOURCE_FILE: &str = ".flux-source.json";

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Source {
    /// "owner/repo" ("" for a folder)
    pub repo: String,
    /// the extension's folder in the repository ("" for the top); imported: the folder on your PC
    pub path: String,
    /// the branch it came from ("" = the repository's default)
    pub branch: String,
    /// "release" | "branch" | "folder" (imported from your PC)
    pub from: String,
    /// the release's version, or the manifest's for a branch
    pub version: String,
    /// the branch's commit it was installed at (branch only)
    pub commit: String,
    /// you said you trust it, having seen what it can do (before it was installed, or when you
    /// first turned it on)
    pub trusted: bool,
    /// what a read of it found when it was installed (None: installed before reads were made)
    pub access: Option<Access>,
}

impl Source {
    /// From GitHub (updates come from there), not imported from a folder.
    pub fn is_github(&self) -> bool {
        self.from != "folder"
    }

    pub fn describe(&self) -> String {
        if !self.is_github() {
            return format!("the folder {}", self.path);
        }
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

/// The folder in what was unpacked (or picked) that holds the extension: `want` inside the top
/// folder (a branch zip has one, "owner-repo-<commit>"), or the one `extension.json` there is.
/// `github`: several there are named the way `install` takes them.
fn find_extension(unpacked: &Path, want: &str, github: bool) -> Result<PathBuf, String> {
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
            if github {
                Err(format!("it has several extensions; name one: owner/repo/{}", names.join(", owner/repo/")))
            } else {
                Err(format!("it has several extensions: pick one of their folders ({})", names.join(", ")))
            }
        }
    }
}

/// Copies a folder, without its `.git` (history isn't part of an extension) and without links
/// (one could point anywhere, or back at itself).
fn copy_dir(from: &Path, to: &Path) -> std::io::Result<()> {
    fs::create_dir_all(to)?;
    for e in fs::read_dir(from)?.flatten() {
        let p = e.path();
        let dest = to.join(e.file_name());
        let ft = e.file_type()?;
        if ft.is_symlink() {
            continue;
        }
        if ft.is_dir() {
            if e.file_name() == ".git" {
                continue;
            }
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
            Some(old) if same_place(&old, &src) => {
                // an update: still trusted if it was
                src.trusted = src.trusted || old.trusted;
                let _ = fs::remove_dir_all(&aside);
                let _ = fs::create_dir_all(aside.parent().unwrap_or(root));
                fs::rename(&dest, &aside).map_err(|e| format!("can't replace {}: {}", dest.display(), e))?;
                updated = true;
            }
            Some(old) => {
                return Err(format!("`{}` is already installed from {}: remove that one first", m.id, old.describe()));
            }
            None => {
                return Err(format!("an extension `{}` is already in {} (put there by hand): remove it first", m.id, dest.display()));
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

/// The same extension as before: from the same repository and folder.
fn same_place(old: &Source, new: &Source) -> bool {
    old.repo.eq_ignore_ascii_case(&new.repo) && old.path == new.path
}

/// An extension downloaded and read, not installed yet: what it can do is shown, then it's
/// installed (`commit`) or not (`discard`).
#[derive(Clone, Debug)]
pub struct Staged {
    pub manifest: Manifest,
    /// its folder, inside `work`
    pub dir: PathBuf,
    /// the download's own folder (it goes once the extension is in, or isn't wanted)
    work: PathBuf,
    /// where it comes from
    pub src: Source,
    /// the copy it would replace (an update): where that one came from, and what it could do
    pub installed: Option<Source>,
    /// what a read of it found
    pub access: Access,
}

impl Staged {
    pub fn id(&self) -> &str {
        &self.manifest.id
    }

    /// The findings the copy it replaces didn't have (none for a new one: it's all new).
    pub fn new_findings(&self) -> Vec<String> {
        match self.installed.as_ref().and_then(|s| s.access.as_ref()) {
            Some(before) => self.access.new_since(before),
            None => Vec::new(),
        }
    }

    /// Whether you're asked before it goes in: always for a new one; for an update of one you
    /// trusted, when it can do something the old copy couldn't (or the old copy was never read).
    /// An update of one never trusted goes in as it is (it's asked about when it's turned on).
    pub fn needs_review(&self) -> bool {
        match &self.installed {
            None => true,
            Some(old) if !old.trusted => false,
            Some(old) => match &old.access {
                Some(before) => !self.access.new_since(before).is_empty(),
                None => true,
            },
        }
    }
}

/// Downloads an extension from GitHub ("owner/repo[@branch][/folder]") and reads it, installing
/// nothing. It's checked like any extension, and must be able to go in: new, or an update of the
/// one from the same place.
pub fn fetch(root: &Path, target: &str) -> Result<Staged, String> {
    let t = parse_target(target)?;
    let work = work_dir()?;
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
        let _ = fs::remove_file(&zip);
        let dir = find_extension(&unpacked, &t.path, true)?;
        stage(root, &work, dir, src)
    })();
    if res.is_err() {
        let _ = fs::remove_dir_all(&work);
    }
    res
}

/// A new, empty folder for one download or import (in %TEMP%: it never sits in the extensions
/// folder, where it would be found as one).
fn work_dir() -> Result<PathBuf, String> {
    static N: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);
    let work = std::env::temp_dir().join(format!(
        "FluxIsland-ext-{}-{}-{}",
        std::process::id(),
        std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0),
        N.fetch_add(1, std::sync::atomic::Ordering::Relaxed)
    ));
    let _ = fs::remove_dir_all(&work);
    fs::create_dir_all(&work).map_err(|e| e.to_string())?;
    Ok(work)
}

/// Copies the extension in `folder` (the folder itself, or the one extension inside it) from your
/// PC and reads it, installing nothing. The copy is what's read and what goes in, so changing the
/// folder afterwards changes nothing; importing the same folder again is an update.
pub fn import(root: &Path, folder: &Path) -> Result<Staged, String> {
    if !folder.is_dir() {
        return Err(format!("{} isn't a folder", folder.display()));
    }
    // looked for in place first (cheap): a wrong pick copies nothing
    let dir = find_extension(folder, "", false)?;
    let dir = dir.canonicalize().map(|d| PathBuf::from(d.to_string_lossy().trim_start_matches(r"\\?\"))).unwrap_or(dir);
    if let Ok(r) = root.canonicalize() {
        let r = PathBuf::from(r.to_string_lossy().trim_start_matches(r"\\?\"));
        if dir.starts_with(&r) {
            return Err("it's already in your extensions folder".to_string());
        }
    }
    let work = work_dir()?;
    let res = (|| {
        let name = dir.file_name().map(|n| n.to_os_string()).unwrap_or_else(|| "extension".into());
        let copy = work.join("x").join(name);
        copy_dir(&dir, &copy).map_err(|e| format!("can't copy {}: {}", dir.display(), e))?;
        let src = Source { from: "folder".into(), path: dir.to_string_lossy().into_owned(), ..Default::default() };
        stage(root, &work, copy, src)
    })();
    if res.is_err() {
        let _ = fs::remove_dir_all(&work);
    }
    res
}

/// Reads the extension unpacked at `dir` (inside `work`), and checks it can go into `root`.
pub(crate) fn stage(root: &Path, work: &Path, dir: PathBuf, mut src: Source) -> Result<Staged, String> {
    let m = Manifest::read(&dir).map_err(|p| format!("it isn't an extension that can be loaded: {}", p.join("; ")))?;
    let dest = root.join(&m.id);
    let installed = if dest.exists() {
        match source_of(&dest) {
            Some(old) if same_place(&old, &src) => Some(old),
            Some(old) => return Err(format!("`{}` is already installed from {}: remove that one first", m.id, old.describe())),
            None => return Err(format!("an extension `{}` is already in {} (put there by hand): remove it first", m.id, dest.display())),
        }
    } else {
        None
    };
    if src.version.is_empty() {
        src.version = m.version.clone();
    }
    let access = review::read(&dir, &m);
    Ok(Staged { manifest: m, dir, work: work.to_path_buf(), src, installed, access })
}

/// Installs what was fetched. `trusted`: you said so, having seen what it can do (an update keeps
/// the trust of the copy it replaces either way). Returns its id, version, and whether it was an
/// update. The download goes, whatever happens.
pub fn commit(root: &Path, staged: Staged, trusted: bool) -> Result<(String, String, bool), String> {
    let mut src = staged.src.clone();
    src.trusted = trusted;
    src.access = Some(staged.access.clone());
    let version = src.version.clone();
    let res = place(root, &staged.dir, src).map(|(id, updated)| (id, version, updated));
    let _ = fs::remove_dir_all(&staged.work);
    res
}

/// Throws away what was fetched (you didn't want it).
pub fn discard(staged: Staged) {
    let _ = fs::remove_dir_all(&staged.work);
}

/// A newer version on GitHub for this source (a release's version, or the branch's new commit,
/// short), or None. One imported from a folder has none (import it again to update it).
pub fn update_available(src: &Source) -> Result<Option<String>, String> {
    if !src.is_github() {
        Ok(None)
    } else if src.from == "release" {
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
        assert!(find_extension(&unpacked, "", true).unwrap_err().contains("several extensions"));
        let one = find_extension(&unpacked, "exts/one", true).unwrap();
        assert!(find_extension(&unpacked, "exts/none", true).is_err());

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
        assert!(place(&installed, &mine, Source { repo: "a/b".into(), ..Default::default() }).unwrap_err().contains("by hand"));
        remove(&installed.join("one")).unwrap();
        assert!(!installed.join("one").exists());
        let _ = fs::remove_dir_all(&root);
    }

    /// Nothing goes in before it's read; what it can do goes in with it; an update of one you
    /// trusted is asked about only when it can do more.
    #[test]
    fn an_extension_is_read_before_it_goes_in_and_updates_ask_only_for_more() {
        let root = std::env::temp_dir().join(format!("flux-ext-stage-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let installed = root.join("installed");
        let src = Source { repo: "owner/repo".into(), from: "release".into(), version: "1.2.0".into(), ..Default::default() };

        // a new one: read, asked about, and only then in, trusted, with what it can do
        let work = root.join("w1");
        ext(&work.join("one"), "one");
        let st = stage(&installed, &work, work.join("one"), src.clone()).unwrap();
        assert!(!installed.join("one").exists(), "staging installs nothing");
        assert!(st.needs_review() && st.installed.is_none());
        assert_eq!(st.access.keys(), vec!["adds".to_string()]);
        let (id, version, updated) = commit(&installed, st, true).unwrap();
        assert_eq!((id.as_str(), version.as_str(), updated), ("one", "1.2.0", false));
        assert!(!work.exists(), "the download goes once it's in");
        let kept = source_of(&installed.join("one")).unwrap();
        assert!(kept.trusted);
        assert_eq!(kept.access.as_ref().map(|a| a.keys()), Some(vec!["adds".to_string()]));

        // an update that can't do more: straight in, still trusted
        let work = root.join("w2");
        ext(&work.join("one"), "one");
        let st = stage(&installed, &work, work.join("one"), src.clone()).unwrap();
        assert!(!st.needs_review() && st.new_findings().is_empty());
        commit(&installed, st, false).unwrap();
        assert!(source_of(&installed.join("one")).unwrap().trusted);

        // an update that brings a helper program: asked about again, the helper named as new
        let work = root.join("w3");
        ext(&work.join("one"), "one");
        fs::write(
            work.join("one").join(FILE_NAME),
            r#"{ "id": "one", "version": "1.3.0", "api": 1, "page": { "file": "P.qml" }, "helper": { "run": "node h.js" } }"#,
        )
        .unwrap();
        let st = stage(&installed, &work, work.join("one"), src.clone()).unwrap();
        assert!(st.needs_review());
        assert_eq!(st.new_findings(), vec!["helper".to_string()]);
        // not wanted: the download goes, the old copy stays as it was
        discard(st);
        assert!(!work.exists());
        assert!(source_of(&installed.join("one")).unwrap().access.unwrap().keys() == vec!["adds".to_string()]);

        // from somewhere else: turned away before anything is read
        let work = root.join("w4");
        ext(&work.join("one"), "one");
        let err = stage(&installed, &work, work.join("one"), Source { repo: "someone/else".into(), ..Default::default() }).unwrap_err();
        assert!(err.contains("already installed"), "{}", err);
        let _ = fs::remove_dir_all(&root);
    }

    /// A folder on your PC: copied (without .git) and read, in only once trusted; the same folder
    /// again is an update; a wrong pick copies nothing.
    #[test]
    fn a_folder_is_imported_like_a_download() {
        let root = std::env::temp_dir().join(format!("flux-ext-import-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let installed = root.join("installed");
        // a folder of yours, with its git history
        let mine = root.join("mine").join("cups");
        ext(&mine, "cups");
        fs::create_dir_all(mine.join(".git")).unwrap();
        fs::write(mine.join(".git").join("HEAD"), "ref").unwrap();

        // picking the folder above it finds the one extension inside
        let st = import(&installed, &root.join("mine")).unwrap();
        assert!(st.needs_review() && st.installed.is_none());
        assert!(!st.src.is_github() && st.src.describe().starts_with("the folder ") && st.src.describe().ends_with("cups"));
        assert!(st.dir.join("P.qml").is_file() && !st.dir.join(".git").exists());
        assert!(!installed.exists(), "reading installs nothing");
        commit(&installed, st, true).unwrap();
        let kept = source_of(&installed.join("cups")).unwrap();
        assert!(kept.trusted && kept.from == "folder");
        assert!(!installed.join("cups").join(".git").exists());
        assert_eq!(update_available(&kept), Ok(None), "a folder isn't asked about on GitHub");

        // the same folder again: an update of a trusted one that can't do more
        let st = import(&installed, &mine).unwrap();
        assert!(st.installed.is_some() && !st.needs_review());
        commit(&installed, st, false).unwrap();
        assert!(source_of(&installed.join("cups")).unwrap().trusted);

        // wrong picks: nothing there, two of them, one already in the extensions folder
        fs::create_dir_all(root.join("empty")).unwrap();
        assert!(import(&installed, &root.join("empty")).unwrap_err().contains("no extension.json"));
        ext(&root.join("two").join("a"), "a");
        ext(&root.join("two").join("b"), "b");
        assert!(import(&installed, &root.join("two")).unwrap_err().contains("pick one of their folders (a, b)"));
        assert!(import(&installed, &installed.join("cups")).unwrap_err().contains("already in your extensions folder"));
        assert!(import(&installed, &root.join("nope")).is_err());
        let _ = fs::remove_dir_all(&root);
    }

    /// A real download and read from GitHub (needs the network), installing nothing: this
    /// repository's Repo watch example, or `FLUX_EXT_TARGET`.
    /// `cargo test live_fetch_from_github -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn live_fetch_from_github() {
        let root = std::env::temp_dir().join(format!("flux-ext-live-install-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let target = std::env::var("FLUX_EXT_TARGET").unwrap_or_else(|_| "riziry/FluxIsland/extensions/examples/repo-watch".into());
        match fetch(&root, &target) {
            Ok(st) => {
                println!("{} {} from {} ({} files, {} read, {} lines)", st.id(), st.src.version, st.src.describe(), st.access.files, st.access.read, st.access.lines);
                for f in &st.access.items {
                    println!("  [{}] {}: {} {:?}", f.level, f.title, f.detail, f.at);
                }
                println!("update available: {:?}", update_available(&st.src));
                discard(st);
            }
            Err(e) => println!("fetch failed: {}", e),
        }
        let _ = fs::remove_dir_all(&root);
    }
}
