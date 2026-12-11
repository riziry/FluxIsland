// GitHub Releases self-updater: checks the latest release, downloads its .zip, verifies it (size and
// SHA-256 as GitHub reports them, a complete package, the stamped PE ProductVersion), swaps the
// whole app folder in (exe, flux_qt_bridge.dll, Qt runtime, fonts: files in use move aside to
// .old) and restarts, watching the new build come up: one that dies before its first tick is
// rolled back to the build that was there.

use crate::app_info::{http_agent_builder, log_write, REPO, USER_AGENT, VERSION};
use crate::services::{AppEvent, EventSink};
use crate::store::{strip_bom, to_wide};
use serde_json::Value;
use std::env;
use std::ffi::c_void;
use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};
use windows::core::PCWSTR;
use windows::Win32::Security::Cryptography::{
    BCryptCloseAlgorithmProvider, BCryptCreateHash, BCryptDestroyHash, BCryptFinishHash, BCryptHashData,
    BCryptOpenAlgorithmProvider, BCRYPT_ALG_HANDLE, BCRYPT_HASH_HANDLE, BCRYPT_OPEN_ALGORITHM_PROVIDER_FLAGS,
    BCRYPT_SHA256_ALGORITHM,
};
use windows::Win32::Storage::FileSystem::{
    GetFileVersionInfoSizeW, GetFileVersionInfoW, VerQueryValueW, VS_FIXEDFILEINFO,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum UpdateState {
    Idle,
    Checking,
    UpToDate,
    Available,
    Downloading,
    Installing,
    Error,
}

#[derive(Clone, Debug)]
pub struct UpdaterSnapshot {
    pub state: UpdateState,
    pub latest_version: String,
    pub page_url: String,
    pub asset_url: String,
    pub asset_name: String,
    /// The asset's size and SHA-256 (lowercase hex) as GitHub reports them (0 / "" when it doesn't).
    pub asset_size: u64,
    pub asset_digest: String,
    pub error: String,
    pub progress: f64,
    pub last_check: Option<Instant>,
}

impl Default for UpdaterSnapshot {
    fn default() -> Self {
        Self {
            state: UpdateState::Idle,
            latest_version: String::new(),
            page_url: String::new(),
            asset_url: String::new(),
            asset_name: String::new(),
            asset_size: 0,
            asset_digest: String::new(),
            error: String::new(),
            progress: 0.0,
            last_check: None,
        }
    }
}

pub struct Updater {
    inner: Arc<Mutex<UpdaterSnapshot>>,
    sink: EventSink,
}

impl Updater {
    pub fn new(sink: EventSink) -> Self {
        Self {
            inner: Arc::new(Mutex::new(UpdaterSnapshot::default())),
            sink,
        }
    }

    pub fn snapshot(&self) -> UpdaterSnapshot {
        self.inner.lock().unwrap().clone()
    }

    pub fn is_busy(&self) -> bool {
        let st = self.inner.lock().unwrap().state;
        matches!(
            st,
            UpdateState::Checking | UpdateState::Downloading | UpdateState::Installing
        )
    }

    /// True when a release repository is configured (see `app_info::REPO`).
    pub fn has_source() -> bool {
        !REPO.trim().is_empty()
    }

    pub fn check_async(&self, announce_on_island: bool) {
        if !Self::has_source() {
            crate::app_info::log_trace("updater: no release source configured (app_info::REPO); skipping check");
            return;
        }
        if self.is_busy() {
            return;
        }
        {
            let mut g = self.inner.lock().unwrap();
            g.state = UpdateState::Checking;
            g.error.clear();
        }
        self.sink.send(AppEvent::UpdaterStateChanged);

        let inner = self.inner.clone();
        let sink = self.sink.clone();
        thread::spawn(move || {
            match check_github_latest() {
                Ok(rel) => {
                    let latest = rel.version.clone();
                    let newer = is_newer(&latest, VERSION);
                    let mut g = inner.lock().unwrap();
                    g.latest_version = latest.clone();
                    g.page_url = rel.page_url;
                    g.asset_url = rel.asset_url;
                    g.asset_name = rel.asset_name;
                    g.asset_size = rel.asset_size;
                    g.asset_digest = rel.asset_digest;
                    g.state = if newer {
                        UpdateState::Available
                    } else {
                        UpdateState::UpToDate
                    };
                    g.last_check = Some(Instant::now());
                    drop(g);
                    sink.send(AppEvent::UpdaterStateChanged);
                    // (a version that was rolled back isn't announced again; About still offers it)
                    if newer && announce_on_island && failed_version().as_deref() != Some(latest.as_str()) {
                        sink.send(AppEvent::UpdaterAutoFound(latest));
                    }
                }
                Err(msg) => {
                    log_write(&format!("update check: {}", msg));
                    let mut g = inner.lock().unwrap();
                    g.error = msg;
                    g.state = UpdateState::Error;
                    g.last_check = Some(Instant::now());
                    drop(g);
                    sink.send(AppEvent::UpdaterStateChanged);
                }
            }
        });
    }

    pub fn install_async(&self) {
        if !Self::has_source() {
            return;
        }
        let (asset_url, asset_name, latest_ver, asset_size, asset_digest) = {
            let mut g = self.inner.lock().unwrap();
            if matches!(
                g.state,
                UpdateState::Checking | UpdateState::Downloading | UpdateState::Installing
            ) || g.asset_url.is_empty()
            {
                return;
            }
            g.progress = 0.0;
            g.state = UpdateState::Downloading;
            g.error.clear();
            (
                g.asset_url.clone(),
                g.asset_name.clone(),
                g.latest_version.clone(),
                g.asset_size,
                g.asset_digest.clone(),
            )
        };
        self.sink.send(AppEvent::UpdaterStateChanged);

        let inner = self.inner.clone();
        let sink = self.sink.clone();
        thread::spawn(move || {
            let asset = Asset { url: asset_url, name: asset_name, size: asset_size, digest: asset_digest };
            let res = perform_install(&asset, &latest_ver, |pct_f| {
                let mut g = inner.lock().unwrap();
                let old_pct = (g.progress * 100.0) as i32;
                let new_pct = (pct_f * 100.0) as i32;
                g.progress = pct_f;
                if new_pct != old_pct {
                    drop(g);
                    sink.send(AppEvent::UpdaterStateChanged);
                }
            });

            match res {
                Ok(()) => {
                    {
                        let mut g = inner.lock().unwrap();
                        g.state = UpdateState::Installing;
                    }
                    sink.send(AppEvent::UpdaterStateChanged);
                    sink.send(AppEvent::UpdaterRestart);
                }
                Err(msg) => {
                    log_write(&format!("update install: {}", msg));
                    let mut g = inner.lock().unwrap();
                    g.error = msg;
                    g.state = UpdateState::Error;
                    drop(g);
                    sink.send(AppEvent::UpdaterStateChanged);
                }
            }
        });
    }
}

/// The latest release, as GitHub describes it.
struct Release {
    version: String,
    page_url: String,
    asset_url: String,
    asset_name: String,
    asset_size: u64,
    asset_digest: String,
}

/// The file to download and what it must turn out to be.
struct Asset {
    url: String,
    name: String,
    size: u64,
    digest: String,
}

fn check_github_latest() -> Result<Release, String> {
    let url = format!("https://api.github.com/repos/{}/releases/latest", REPO);
    let agent = http_agent_builder()
        .timeout(Duration::from_secs(15))
        .user_agent(USER_AGENT)
        .build();
    let resp = match agent
        .get(&url)
        .set("Accept", "application/vnd.github+json")
        .call()
    {
        Ok(r) => r,
        Err(ureq::Error::Status(404, _)) => {
            // (also what a repository that isn't public yet answers)
            return Err(format!("No release published on github.com/{} yet.", REPO))
        }
        Err(ureq::Error::Status(403, _)) => {
            return Err("GitHub rate limit reached. Try again in a while.".to_string())
        }
        Err(_) => return Err("Couldn't reach GitHub. Check your connection.".to_string()),
    };
    let raw = resp.into_string().map_err(|e| e.to_string())?;
    let val: Value =
        serde_json::from_str(strip_bom(&raw)).map_err(|_| "Unexpected answer from GitHub".to_string())?;
    Ok(parse_release(&val))
}

// ---- for extensions (extensions::install): the same checked downloads, from any repository ----

/// A repository's latest release with a .zip on it: (its version, the zip).
pub(crate) struct ReleaseZip {
    pub version: String,
    asset: Asset,
}

/// `owner/repo`'s latest release that has a .zip. `Ok(None)`: it has no release (or none with a
/// zip): take its branch instead.
pub(crate) fn latest_release_zip(repo: &str) -> Result<Option<ReleaseZip>, String> {
    let url = format!("https://api.github.com/repos/{}/releases/latest", repo);
    let agent = http_agent_builder().timeout(Duration::from_secs(15)).user_agent(USER_AGENT).build();
    let resp = match agent.get(&url).set("Accept", "application/vnd.github+json").call() {
        Ok(r) => r,
        Err(ureq::Error::Status(404, _)) => return Ok(None),
        Err(ureq::Error::Status(403, _)) => return Err("GitHub rate limit reached. Try again in a while.".to_string()),
        Err(_) => return Err("Couldn't reach GitHub. Check your connection.".to_string()),
    };
    let raw = resp.into_string().map_err(|e| e.to_string())?;
    let val: Value = serde_json::from_str(strip_bom(&raw)).map_err(|_| "Unexpected answer from GitHub".to_string())?;
    let rel = parse_release(&val);
    if rel.asset_url.is_empty() {
        return Ok(None);
    }
    Ok(Some(ReleaseZip {
        version: rel.version,
        asset: Asset { url: rel.asset_url, name: rel.asset_name, size: rel.asset_size, digest: rel.asset_digest },
    }))
}

/// Downloads a release's zip to `path`, checked by size and SHA-256 as an update is.
pub(crate) fn download_release_zip(rel: &ReleaseZip, path: &Path) -> Result<(), String> {
    download_verified(&rel.asset, path, |_| {})
}

/// Downloads a branch of `owner/repo` ("" = its default) as a zip to `path` (GitHub makes it;
/// there's no checksum to check it against, only the connection's TLS).
pub(crate) fn download_branch_zip(repo: &str, branch: &str, path: &Path) -> Result<(), String> {
    let asset = Asset {
        url: if branch.is_empty() {
            format!("https://api.github.com/repos/{}/zipball", repo)
        } else {
            format!("https://api.github.com/repos/{}/zipball/{}", repo, branch)
        },
        name: format!("{}.zip", repo.replace('/', "-")),
        size: 0,
        digest: String::new(),
    };
    download_verified(&asset, path, |_| {})
}

/// The commit a branch of `owner/repo` ("" = its default) is at ("" when GitHub doesn't say).
pub(crate) fn latest_commit(repo: &str, branch: &str) -> Result<String, String> {
    let url = format!("https://api.github.com/repos/{}/commits/{}", repo, if branch.is_empty() { "HEAD" } else { branch });
    let agent = http_agent_builder().timeout(Duration::from_secs(15)).user_agent(USER_AGENT).build();
    match agent.get(&url).set("Accept", "application/vnd.github.sha").call() {
        Ok(r) => Ok(r.into_string().map(|s| s.trim().to_string()).unwrap_or_default()),
        Err(ureq::Error::Status(404, _)) => Err(format!("github.com/{} isn't there (or isn't public)", repo)),
        Err(ureq::Error::Status(403, _)) => Err("GitHub rate limit reached. Try again in a while.".to_string()),
        Err(_) => Err("Couldn't reach GitHub. Check your connection.".to_string()),
    }
}

/// Unpacks a zip (entries that would land outside `dst` are skipped).
pub(crate) fn unzip(zip_file: &Path, dst: &Path) -> Result<(), String> {
    extract_zip(zip_file, dst)
}

fn parse_release(val: &Value) -> Release {
    let s = |v: Option<&Value>| v.and_then(|v| v.as_str()).unwrap_or("").to_string();
    let mut rel = Release {
        version: s(val.get("tag_name")).trim_start_matches(['v', 'V']).to_string(),
        page_url: s(val.get("html_url")),
        asset_url: String::new(),
        asset_name: String::new(),
        asset_size: 0,
        asset_digest: String::new(),
    };
    // the portable zip: an exe alone can't update the app, its bridge and Qt runtime come along
    let pick = val.get("assets").and_then(|a| a.as_array()).and_then(|assets| {
        assets.iter().find(|a| {
            a.get("name")
                .and_then(|n| n.as_str())
                .map(|n| n.to_ascii_lowercase().ends_with(".zip"))
                .unwrap_or(false)
        })
    });
    if let Some(p) = pick {
        rel.asset_url = s(p.get("browser_download_url"));
        rel.asset_name = s(p.get("name"));
        rel.asset_size = p.get("size").and_then(|v| v.as_u64()).unwrap_or(0);
        // "sha256:<hex>" (GitHub has listed it for every asset since 2025)
        rel.asset_digest = s(p.get("digest"))
            .strip_prefix("sha256:")
            .map(|h| h.trim().to_ascii_lowercase())
            .filter(|h| h.len() == 64 && h.chars().all(|c| c.is_ascii_hexdigit()))
            .unwrap_or_default();
    }
    rel
}

/// Downloads `asset` to `path`, checking it arrived whole and unchanged: the size GitHub gave (or
/// the server's Content-Length), and its SHA-256 when GitHub gave one.
fn download_verified<F: FnMut(f64)>(asset: &Asset, path: &Path, mut on_prog: F) -> Result<(), String> {
    // No cap on the whole download (60 MB on a slow line takes minutes), only on silence: a
    // connection that stops sending for 30 s is given up on.
    let agent = http_agent_builder()
        .timeout_connect(Duration::from_secs(15))
        .timeout_read(Duration::from_secs(30))
        .user_agent(USER_AGENT)
        .build();
    let resp = agent
        .get(&asset.url)
        .call()
        .map_err(|_| "Couldn't reach GitHub. Check your connection.".to_string())?;
    let total = match asset.size {
        0 => resp.header("Content-Length").and_then(|s| s.parse::<u64>().ok()).unwrap_or(0),
        n => n,
    };
    let mut hasher = Sha256::new()?;
    let mut f = File::create(path).map_err(|e| e.to_string())?;
    let mut rd = resp.into_reader();
    let mut buf = vec![0u8; 1 << 16];
    let mut got = 0u64;
    loop {
        let n = rd
            .read(&mut buf)
            .map_err(|_| "The download stopped half-way. Check your connection and try again.".to_string())?;
        if n == 0 {
            break;
        }
        f.write_all(&buf[..n]).map_err(|e| e.to_string())?;
        hasher.update(&buf[..n])?;
        got += n as u64;
        if total > 0 {
            on_prog((got as f64 / total as f64).clamp(0.0, 1.0));
        }
    }
    f.flush().map_err(|e| e.to_string())?;
    if total > 0 && got != total {
        return Err(format!(
            "The download is incomplete ({} of {} bytes). Nothing was changed; try again.",
            got, total
        ));
    }
    let sum = hasher.finish()?;
    if !asset.digest.is_empty() && sum != asset.digest {
        return Err("The download doesn't match the release (its SHA-256 differs). Nothing was changed.".to_string());
    }
    // (a release's file should have one; a branch's zip, made by GitHub on the spot, never does)
    if asset.digest.is_empty() && asset.size > 0 {
        log_write(&format!("update: {} has no SHA-256 on GitHub; checked its size only ({})", asset.name, sum));
    }
    Ok(())
}

/// What a release zip must hold beside FluxIsland.exe for the app to start from it.
const PACKAGE_FILES: &[&str] = &[
    "flux_qt_bridge.dll",
    "Qt6Core.dll",
    "Qt6Gui.dll",
    "Qt6Qml.dll",
    "Qt6Quick.dll",
    "platforms\\qwindows.dll",
];

/// Checks an unpacked release: FluxIsland.exe somewhere in `dir`, the bridge and the Qt runtime
/// beside it, and the exe stamped with `version` ("" = any). Returns the folder the exe is in and
/// the exe. The updater runs it on every download, and release.bat on every zip it makes (through
/// `--check-package`), so a package that would fail to update is caught before it's published.
pub fn check_package(dir: &Path, version: &str) -> Result<(PathBuf, PathBuf), String> {
    let exe = find_file_recursive(dir, "fluxisland.exe").ok_or_else(|| "The package has no FluxIsland.exe".to_string())?;
    let pkg = exe.parent().unwrap_or(dir).to_path_buf();
    let missing: Vec<&str> = PACKAGE_FILES.iter().copied().filter(|f| !pkg.join(f).is_file()).collect();
    if !missing.is_empty() {
        return Err(format!("The package is incomplete: no {} beside FluxIsland.exe", missing.join(", ")));
    }
    let got = exe_version(&exe);
    if got.is_empty() {
        return Err("The package's FluxIsland.exe carries no version".to_string());
    }
    if !version.is_empty() && (is_newer(&got, version) || is_newer(version, &got)) {
        return Err(format!("The package's FluxIsland.exe is v{}, not v{}", got, version));
    }
    Ok((pkg, exe))
}

/// `FluxIsland.exe --check-package <zip> [version]`: unpacks the zip to a temporary folder and runs
/// `check_package` on it. Prints what it found; exit code 0 when the updater would take it.
pub fn check_package_cli(zip: &Path, version: &str) -> i32 {
    let work = env::temp_dir().join(format!("FluxIsland-check-{}", std::process::id()));
    let _ = fs::remove_dir_all(&work);
    // (the version is read before the unpacked copy goes)
    let res = extract_zip(zip, &work).and_then(|()| check_package(&work, version)).map(|(_, exe)| exe_version(&exe));
    let _ = fs::remove_dir_all(&work);
    match res {
        Ok(found) => {
            let sum = file_sha256(zip).unwrap_or_default();
            println!("OK: {} is a complete v{} package (SHA-256 {})", zip.display(), found, sum);
            0
        }
        Err(e) => {
            println!("FAILED: {}: {}", zip.display(), e);
            1
        }
    }
}

fn perform_install<F>(asset: &Asset, latest_ver: &str, on_prog: F) -> Result<(), String>
where
    F: FnMut(f64),
{
    let work = env::temp_dir().join("FluxIsland-update");
    let _ = fs::remove_dir_all(&work);
    fs::create_dir_all(&work).map_err(|e| e.to_string())?;

    let fname = Path::new(&asset.name)
        .file_name()
        .and_then(|s| s.to_str())
        .filter(|s| !s.is_empty())
        .unwrap_or("update.zip")
        .to_string();
    // the whole app folder
    if !fname.to_ascii_lowercase().ends_with(".zip") {
        return Err("The release has no .zip to update from.".to_string());
    }
    let dl_path = work.join(&fname);
    download_verified(asset, &dl_path, on_prog)?;

    let ex_dir = work.join("x");
    extract_zip(&dl_path, &ex_dir)?;
    let (pkg, new_exe) = check_package(&ex_dir, latest_ver).map_err(|e| {
        format!("{}. Nothing was changed; the release needs a fresh build.", e)
    })?;
    let got_ver = exe_version(&new_exe);
    if !is_newer(&got_ver, VERSION) {
        return Err(format!(
            "The v{} download contains version {}, not something newer than this one. Nothing was changed.",
            latest_ver, got_ver
        ));
    }

    let cur_exe = env::current_exe().map_err(|e| e.to_string())?;
    let cur_dir = cur_exe
        .parent()
        .unwrap_or_else(|| Path::new("."))
        .to_path_buf();
    if !cur_dir.join("flux_qt_bridge.dll").is_file() {
        // a build folder's exe (the bridge and Qt live in target\release): the build updates it
        return Err("This copy runs from a build folder. Build it, or install it first.".to_string());
    }
    let done = swap_in(&pkg, &new_exe, &cur_dir, &cur_exe)?;
    write_pending(&cur_dir, latest_ver, &done);
    log_write(&format!("update: v{} in place ({} files changed); waiting for it to start", latest_ver, done.len()));

    let _ = fs::remove_dir_all(&work);
    Ok(())
}

// ---- after the swap: the new build has to come up, or the old one comes back ----------------

/// Written next to the exe by an update, removed by the new build's first tick (`confirm_update`).
/// Lists what the swap did, so it can be undone: `replaced\t<file>\t<where the old one went>` and
/// `added\t<file>`.
const PENDING: &str = "update-pending.txt";
/// Left by a rollback for the build that's back: its next start says the update didn't work.
const ROLLED_BACK: &str = "update-rolled-back.txt";

fn app_dir() -> Option<PathBuf> {
    env::current_exe().ok()?.parent().map(Path::to_path_buf)
}

fn write_pending(dir: &Path, version: &str, done: &[(PathBuf, Option<PathBuf>)]) {
    let mut text = format!("version\t{}\r\nfrom\t{}\r\n", version, VERSION);
    for (dst, old) in done {
        match old {
            Some(o) => text.push_str(&format!("replaced\t{}\t{}\r\n", dst.display(), o.display())),
            None => text.push_str(&format!("added\t{}\r\n", dst.display())),
        }
    }
    let _ = fs::write(dir.join(PENDING), text);
}

/// The version an update put in place and that hasn't come up yet.
fn pending_version(dir: &Path) -> Option<String> {
    let text = fs::read_to_string(dir.join(PENDING)).ok()?;
    text.lines()
        .find_map(|l| l.strip_prefix("version\t"))
        .map(|v| v.trim().to_string())
}

/// The new build is up (its first tick: Qt and the QML loaded): the update stands, and what it set
/// aside can go.
pub fn confirm_update() {
    let Some(dir) = app_dir() else { return };
    let Some(ver) = pending_version(&dir) else { return };
    let _ = fs::remove_file(dir.join(PENDING));
    if ver == VERSION {
        let _ = fs::remove_file(dir.join(FAILED));
    }
    log_write(&format!("update: v{} started fine", ver));
    cleanup_old();
}

/// Undoes an update from its PENDING list: every replaced file back, every added one gone.
/// Returns the version that was taken out.
fn roll_back(dir: &Path) -> Result<String, String> {
    let text = fs::read_to_string(dir.join(PENDING)).map_err(|e| e.to_string())?;
    let mut version = String::new();
    let mut failures = 0;
    for line in text.lines() {
        let parts: Vec<&str> = line.split('\t').collect();
        match parts.as_slice() {
            ["version", v] => version = v.trim().to_string(),
            ["replaced", dst, old] => {
                let (dst, old) = (Path::new(dst), Path::new(old));
                if old.exists() {
                    let _ = fs::remove_file(dst);
                    if fs::rename(old, dst).is_err() {
                        failures += 1;
                    }
                }
            }
            ["added", dst] => {
                let _ = fs::remove_file(dst);
            }
            _ => {}
        }
    }
    let _ = fs::remove_file(dir.join(PENDING));
    if failures > 0 {
        return Err(format!("{} files couldn't be put back", failures));
    }
    Ok(version)
}

/// A version that was rolled back (its announcement on the island isn't repeated).
const FAILED: &str = "update-failed.txt";

fn failed_version() -> Option<String> {
    let dir = app_dir()?;
    fs::read_to_string(dir.join(FAILED)).ok().map(|s| s.trim().to_string())
}

/// After an update's swap the old process, its window already closed, starts the new build and
/// watches it come up. Confirmed (its first tick): done. Gone before that with a failure (it
/// crashed, or Windows couldn't load it): the old build is put back and started again, with a note
/// saying why. Still starting after `wait`: it's left to it.
pub fn relaunch_and_watch(wait: Duration) {
    let Ok(exe) = env::current_exe() else { return };
    let Some(dir) = exe.parent().map(Path::to_path_buf) else { return };
    let start = || std::process::Command::new(&exe).args(["--silent", "--restart"]).spawn();
    let outcome = watch_new_build(&dir, start, wait);
    log_write(&format!("update: {:?}", outcome));
}

#[derive(Debug, PartialEq)]
enum Watch {
    /// the new build reached its first tick
    Confirmed,
    /// it stopped with a failure before that; the old build is back (and started again)
    RolledBack(String),
    RollbackFailed(String),
    /// it quit on its own before it was up (another island was already running …): not a failure
    QuitCleanly,
    /// still starting when the watch ended
    StillStarting,
    CouldNotStart(String),
}

fn watch_new_build<F>(dir: &Path, start: F, wait: Duration) -> Watch
where
    F: Fn() -> std::io::Result<std::process::Child>,
{
    let mut child = match start() {
        Ok(c) => c,
        Err(e) => return Watch::CouldNotStart(e.to_string()),
    };
    let t0 = Instant::now();
    loop {
        if pending_version(dir).is_none() {
            return Watch::Confirmed;
        }
        if let Ok(Some(status)) = child.try_wait() {
            // (it may have confirmed just before it went)
            if pending_version(dir).is_none() {
                return Watch::Confirmed;
            }
            let code = status.code().unwrap_or(-1);
            if code == 0 {
                return Watch::QuitCleanly;
            }
            log_write(&format!(
                "update: the new build stopped before it was up (exit {:#x}); putting v{} back",
                code as u32, VERSION
            ));
            return match roll_back(dir) {
                Ok(v) => {
                    let _ = fs::write(dir.join(ROLLED_BACK), &v);
                    let _ = fs::write(dir.join(FAILED), &v);
                    let _ = start();
                    Watch::RolledBack(v)
                }
                Err(e) => Watch::RollbackFailed(e),
            };
        }
        if t0.elapsed() > wait {
            return Watch::StillStarting;
        }
        thread::sleep(Duration::from_millis(100));
    }
}

/// The version a rollback took out, once (for the note at start).
pub fn take_rolled_back() -> Option<String> {
    let path = app_dir()?.join(ROLLED_BACK);
    let v = fs::read_to_string(&path).ok()?;
    let _ = fs::remove_file(&path);
    Some(v.trim().to_string())
}

// ---- SHA-256, by Windows' own crypto (CNG) ----------------------------------------------------

struct Sha256 {
    alg: BCRYPT_ALG_HANDLE,
    hash: BCRYPT_HASH_HANDLE,
}

impl Sha256 {
    fn new() -> Result<Self, String> {
        unsafe {
            let mut alg = BCRYPT_ALG_HANDLE::default();
            if BCryptOpenAlgorithmProvider(&mut alg, BCRYPT_SHA256_ALGORITHM, PCWSTR::null(), BCRYPT_OPEN_ALGORITHM_PROVIDER_FLAGS(0)).is_err() {
                return Err("SHA-256 isn't available".to_string());
            }
            let mut hash = BCRYPT_HASH_HANDLE::default();
            if BCryptCreateHash(alg, &mut hash, None, None, 0).is_err() {
                let _ = BCryptCloseAlgorithmProvider(alg, 0);
                return Err("SHA-256 isn't available".to_string());
            }
            Ok(Self { alg, hash })
        }
    }

    fn update(&mut self, data: &[u8]) -> Result<(), String> {
        unsafe { BCryptHashData(self.hash, data, 0).ok().map_err(|e| e.to_string()) }
    }

    /// Lowercase hex.
    fn finish(self) -> Result<String, String> {
        let mut out = [0u8; 32];
        unsafe { BCryptFinishHash(self.hash, &mut out, 0).ok().map_err(|e| e.to_string())? };
        Ok(out.iter().map(|b| format!("{:02x}", b)).collect())
    }
}

impl Drop for Sha256 {
    fn drop(&mut self) {
        unsafe {
            let _ = BCryptDestroyHash(self.hash);
            let _ = BCryptCloseAlgorithmProvider(self.alg, 0);
        }
    }
}

fn file_sha256(path: &Path) -> Result<String, String> {
    let mut f = File::open(path).map_err(|e| e.to_string())?;
    let mut h = Sha256::new()?;
    let mut buf = vec![0u8; 1 << 16];
    loop {
        let n = f.read(&mut buf).map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n])?;
    }
    h.finish()
}

/// Where `swap_in` lists the files it set aside, for `cleanup_old` at the next start
const OLD_LIST: &str = "update-leftovers.txt";

/// Puts every file of the release folder `pkg` into `dir`: the exe, its UI bridge, the Qt runtime,
/// fonts and notices, so they always come from one build (`pkg_exe` lands as `exe`, whatever this
/// copy is called). A file in use can't be overwritten but can be renamed, so each one that differs
/// moves aside to `<name>.old` first; when something fails half-way, everything moves back and
/// nothing has changed. Returns what it did: each file put in place, and where the one it replaced
/// went (None for a file that's new).
fn swap_in(pkg: &Path, pkg_exe: &Path, dir: &Path, exe: &Path) -> Result<Vec<(PathBuf, Option<PathBuf>)>, String> {
    let mut files = Vec::new();
    collect_files(pkg, &mut files);
    // (the file put in place, where the one it replaced went)
    let mut done: Vec<(PathBuf, Option<PathBuf>)> = Vec::new();
    let undo = |done: &[(PathBuf, Option<PathBuf>)]| {
        for (dst, old) in done.iter().rev() {
            let _ = fs::remove_file(dst);
            if let Some(o) = old {
                let _ = fs::rename(o, dst);
            }
        }
    };
    let failed = |what: &str, dst: &Path, e: std::io::Error| {
        if e.kind() == std::io::ErrorKind::PermissionDenied {
            "No permission to replace the app files. Install it through the setup wizard first.".to_string()
        } else {
            format!("Couldn't {} {} ({}). Nothing was changed.", what, dst.display(), e)
        }
    };
    for src in &files {
        let dst = if src == pkg_exe {
            exe.to_path_buf()
        } else {
            match src.strip_prefix(pkg) {
                Ok(rel) => dir.join(rel),
                Err(_) => continue,
            }
        };
        if same_bytes(src, &dst) {
            continue;
        }
        let mut old = None;
        if dst.exists() {
            let aside = aside_name(&dst);
            if let Err(e) = fs::rename(&dst, &aside) {
                undo(&done);
                return Err(failed("replace", &dst, e));
            }
            old = Some(aside);
        } else if let Some(p) = dst.parent() {
            let _ = fs::create_dir_all(p);
        }
        if let Err(e) = fs::copy(src, &dst) {
            if let Some(o) = &old {
                let _ = fs::rename(o, &dst);
            }
            undo(&done);
            return Err(failed("write", &dst, e));
        }
        done.push((dst, old));
    }
    let leftovers: String = done
        .iter()
        .filter_map(|(_, o)| o.as_ref())
        .map(|o| format!("{}\r\n", o.display()))
        .collect();
    if !leftovers.is_empty() {
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(dir.join(OLD_LIST)) {
            let _ = f.write_all(leftovers.as_bytes());
        }
    }
    Ok(done)
}

fn collect_files(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(rd) = fs::read_dir(dir) else { return };
    for p in rd.flatten().map(|e| e.path()) {
        if p.is_dir() {
            collect_files(&p, out);
        } else {
            out.push(p);
        }
    }
}

fn same_bytes(a: &Path, b: &Path) -> bool {
    match (fs::metadata(a), fs::metadata(b)) {
        (Ok(ma), Ok(mb)) if ma.len() == mb.len() => {
            matches!((fs::read(a), fs::read(b)), (Ok(x), Ok(y)) if x == y)
        }
        _ => false,
    }
}

/// `<file>.old`, or `<file>.<pid>.old` when an older one is still in use
fn aside_name(p: &Path) -> PathBuf {
    let plain = PathBuf::from(format!("{}.old", p.display()));
    if !plain.exists() || fs::remove_file(&plain).is_ok() {
        plain
    } else {
        PathBuf::from(format!("{}.{}.old", p.display(), std::process::id()))
    }
}

fn extract_zip(zip_file: &Path, dst_dir: &Path) -> Result<(), String> {
    let f = File::open(zip_file).map_err(|e| e.to_string())?;
    let mut archive = zip::ZipArchive::new(f).map_err(|e| e.to_string())?;
    for i in 0..archive.len() {
        let mut entry = archive.by_index(i).map_err(|e| e.to_string())?;
        let Some(rel) = entry.enclosed_name().map(|p| p.to_path_buf()) else {
            continue;
        };
        let out = dst_dir.join(rel);
        if entry.is_dir() {
            let _ = fs::create_dir_all(&out);
        } else {
            if let Some(p) = out.parent() {
                let _ = fs::create_dir_all(p);
            }
            let mut outfile = File::create(&out).map_err(|e| e.to_string())?;
            std::io::copy(&mut entry, &mut outfile).map_err(|e| e.to_string())?;
        }
    }
    Ok(())
}

fn find_file_recursive(dir: &Path, lower_name: &str) -> Option<PathBuf> {
    let rd = fs::read_dir(dir).ok()?;
    for e in rd.flatten() {
        let p = e.path();
        if p.is_dir() {
            if let Some(found) = find_file_recursive(&p, lower_name) {
                return Some(found);
            }
        } else if p
            .file_name()
            .and_then(|n| n.to_str())
            .map(|n| n.eq_ignore_ascii_case(lower_name))
            .unwrap_or(false)
        {
            return Some(p);
        }
    }
    None
}

/// Deletes what the last update set aside (`swap_in`): the files in `OLD_LIST`, and any
/// `<exe>.old` beside the exe. Whatever is still in use stays listed for the next start. Not while
/// an update waits for the new build to come up: those files are the way back.
pub fn cleanup_old() {
    let Ok(cur) = env::current_exe() else { return };
    let Some(dir) = cur.parent() else { return };
    if dir.join(PENDING).exists() {
        return;
    }
    let list = dir.join(OLD_LIST);
    if let Ok(text) = fs::read_to_string(&list) {
        let dir_low = dir.to_string_lossy().to_ascii_lowercase();
        let keep: String = text
            .lines()
            .map(str::trim)
            .filter(|l| !l.is_empty())
            .filter(|l| {
                let low = l.to_ascii_lowercase();
                // only what an update put there: `.old` files inside this folder
                let ours = low.starts_with(&dir_low) && low.ends_with(".old");
                ours && Path::new(l).exists() && fs::remove_file(l).is_err()
            })
            .map(|l| format!("{}\r\n", l))
            .collect();
        if keep.is_empty() {
            let _ = fs::remove_file(&list);
        } else {
            let _ = fs::write(&list, keep);
        }
    }
    let Some(stem) = cur.file_name().and_then(|s| s.to_str()) else {
        return;
    };
    let prefix = stem.to_ascii_lowercase();
    if let Ok(rd) = fs::read_dir(dir) {
        for e in rd.flatten() {
            let p = e.path();
            if let Some(name) = p.file_name().and_then(|s| s.to_str()) {
                let low = name.to_ascii_lowercase();
                if low.starts_with(&prefix) && low.ends_with(".old") {
                    let _ = fs::remove_file(p);
                }
            }
        }
    }
}

pub fn exe_version(path: &Path) -> String {
    unsafe {
        let wide = to_wide(path);
        let mut handle = 0u32;
        let sz = GetFileVersionInfoSizeW(PCWSTR(wide.as_ptr()), Some(&mut handle));
        if sz == 0 {
            return String::new();
        }
        let mut buf = vec![0u8; sz as usize];
        if GetFileVersionInfoW(PCWSTR(wide.as_ptr()), 0, sz, buf.as_mut_ptr() as *mut c_void)
            .is_err()
        {
            return String::new();
        }
        let sub_block: Vec<u16> = vec![b'\\' as u16, 0];
        let mut ptr: *mut c_void = std::ptr::null_mut();
        let mut len = 0u32;
        if !VerQueryValueW(
            buf.as_ptr() as *const c_void,
            PCWSTR(sub_block.as_ptr()),
            &mut ptr,
            &mut len,
        )
        .as_bool()
            || ptr.is_null()
            || (len as usize) < std::mem::size_of::<VS_FIXEDFILEINFO>()
        {
            return String::new();
        }
        let ffi = &*(ptr as *const VS_FIXEDFILEINFO);
        let major = ffi.dwProductVersionMS >> 16;
        let minor = ffi.dwProductVersionMS & 0xFFFF;
        let patch = ffi.dwProductVersionLS >> 16;
        let build = ffi.dwProductVersionLS & 0xFFFF;
        if major == 0 && minor == 0 && patch == 0 && build == 0 {
            String::new()
        } else if build == 0 {
            format!("{}.{}.{}", major, minor, patch)
        } else {
            format!("{}.{}.{}.{}", major, minor, patch, build)
        }
    }
}

pub fn is_newer(latest: &str, current: &str) -> bool {
    let parse_v = |s: &str| -> Option<Vec<u32>> {
        let cleaned: String = s
            .chars()
            .take_while(|c| c.is_ascii_digit() || *c == '.')
            .collect();
        let trimmed = cleaned.trim_matches('.');
        if trimmed.is_empty() {
            return None;
        }
        let mut parts: Vec<u32> = trimmed
            .split('.')
            .map(|p| p.parse::<u32>().ok())
            .collect::<Option<Vec<_>>>()?;
        while parts.len() < 4 {
            parts.push(0);
        }
        Some(parts)
    };
    let (Some(a), Some(b)) = (parse_v(latest), parse_v(current)) else {
        return false;
    };
    a > b
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::windows::fs::OpenOptionsExt;

    /// A release folder and an installed folder with one changed, one equal, one new file
    fn setup(name: &str) -> (PathBuf, PathBuf, PathBuf) {
        let root = env::temp_dir().join(format!("fi-swap-{}-{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let (pkg, dir) = (root.join("pkg"), root.join("app"));
        for d in [pkg.join("qml"), dir.join("qml")] {
            fs::create_dir_all(d).unwrap();
        }
        fs::write(pkg.join("FluxIsland.exe"), "new exe").unwrap();
        fs::write(pkg.join("flux_qt_bridge.dll"), "new bridge").unwrap();
        fs::write(pkg.join("qml").join("same.qml"), "same").unwrap();
        fs::write(pkg.join("qml").join("added.qml"), "added").unwrap();
        fs::write(dir.join("FluxIsland.exe"), "old exe").unwrap();
        fs::write(dir.join("flux_qt_bridge.dll"), "old bridge").unwrap();
        fs::write(dir.join("qml").join("same.qml"), "same").unwrap();
        (root, pkg, dir)
    }

    #[test]
    fn swap_in_replaces_the_whole_folder() {
        let (root, pkg, dir) = setup("ok");
        let n = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap().len();
        assert_eq!(n, 3, "exe, bridge and the new file; the equal one is skipped");
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "new exe");
        assert_eq!(fs::read_to_string(dir.join("flux_qt_bridge.dll")).unwrap(), "new bridge");
        assert_eq!(fs::read_to_string(dir.join("qml").join("added.qml")).unwrap(), "added");
        assert!(!dir.join("qml").join("same.qml.old").exists());
        let list = fs::read_to_string(dir.join(OLD_LIST)).unwrap();
        assert_eq!(list.lines().count(), 2);
        assert_eq!(fs::read_to_string(dir.join("flux_qt_bridge.dll.old")).unwrap(), "old bridge");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn swap_in_puts_everything_back_when_a_file_is_locked() {
        let (root, pkg, dir) = setup("locked");
        // the last file to go in (after the exe and the bridge) is held open without
        // FILE_SHARE_DELETE, so it can't be renamed aside: what went in before must come back out
        fs::write(pkg.join("qml").join("zz.qml"), "new").unwrap();
        fs::write(dir.join("qml").join("zz.qml"), "old").unwrap();
        let _lock = fs::OpenOptions::new()
            .read(true)
            .share_mode(0)
            .open(dir.join("qml").join("zz.qml"))
            .unwrap();
        let err = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap_err();
        assert!(err.contains("Nothing was changed") || err.contains("No permission"), "{}", err);
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "old exe");
        assert_eq!(fs::read_to_string(dir.join("flux_qt_bridge.dll")).unwrap(), "old bridge");
        assert!(!dir.join("FluxIsland.exe.old").exists());
        assert!(!dir.join("flux_qt_bridge.dll.old").exists());
        assert!(!dir.join("qml").join("added.qml").exists());
        drop(_lock);
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn sha256_matches_the_standard_vectors() {
        let hex = |data: &[u8]| {
            let mut h = Sha256::new().unwrap();
            h.update(data).unwrap();
            h.finish().unwrap()
        };
        assert_eq!(hex(b""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
        assert_eq!(hex(b"abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
        // in pieces, as a download arrives
        let mut h = Sha256::new().unwrap();
        for chunk in b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".chunks(7) {
            h.update(chunk).unwrap();
        }
        assert_eq!(h.finish().unwrap(), "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
    }

    #[test]
    fn a_release_gives_its_zip_size_and_digest() {
        let val: Value = serde_json::from_str(
            r#"{"tag_name":"v2.11.0","html_url":"https://x/r","assets":[
                {"name":"FluxIsland-Setup-v2.11.0.exe","size":5,"digest":"sha256:00"},
                {"name":"FluxIsland-v2.11.0.zip","size":61234567,"browser_download_url":"https://x/z",
                 "digest":"sha256:ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef0123456789"}]}"#,
        )
        .unwrap();
        let r = parse_release(&val);
        assert_eq!(r.version, "2.11.0");
        assert_eq!(r.asset_name, "FluxIsland-v2.11.0.zip");
        assert_eq!(r.asset_size, 61234567);
        assert_eq!(r.asset_digest, "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789");
        // an older release without digests: size only
        let old: Value = serde_json::from_str(r#"{"tag_name":"v2.6.0","assets":[{"name":"a.zip","size":9}]}"#).unwrap();
        assert_eq!(parse_release(&old).asset_digest, "");
    }

    #[test]
    fn an_incomplete_package_is_refused() {
        let root = env::temp_dir().join(format!("fi-pkg-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let pkg = root.join("FluxIsland");
        fs::create_dir_all(pkg.join("platforms")).unwrap();
        fs::write(pkg.join("FluxIsland.exe"), "x").unwrap();
        let err = check_package(&root, "").unwrap_err();
        assert!(err.contains("flux_qt_bridge.dll") && err.contains("Qt6Core.dll"), "{}", err);
        for f in PACKAGE_FILES {
            fs::write(pkg.join(f), "x").unwrap();
        }
        // complete now, but this "exe" carries no version
        let err = check_package(&root, "").unwrap_err();
        assert!(err.contains("no version"), "{}", err);
        assert!(check_package(&root.join("nothing-here"), "").is_err());
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn a_rollback_puts_the_old_build_back_exactly() {
        let (root, pkg, dir) = setup("rollback");
        let done = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap();
        write_pending(&dir, "9.9.9", &done);
        assert_eq!(pending_version(&dir).as_deref(), Some("9.9.9"));
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "new exe");
        let v = roll_back(&dir).unwrap();
        assert_eq!(v, "9.9.9");
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "old exe");
        assert_eq!(fs::read_to_string(dir.join("flux_qt_bridge.dll")).unwrap(), "old bridge");
        assert!(!dir.join("qml").join("added.qml").exists(), "a file the update added goes");
        assert_eq!(fs::read_to_string(dir.join("qml").join("same.qml")).unwrap(), "same");
        assert!(!dir.join("FluxIsland.exe.old").exists());
        assert!(pending_version(&dir).is_none());
        let _ = fs::remove_dir_all(&root);
    }

    // (raw: cmd.exe doesn't read the quotes Rust's argument escaping would add)
    fn cmd(script: &str) -> std::io::Result<std::process::Child> {
        use std::os::windows::process::CommandExt;
        std::process::Command::new("cmd.exe").raw_arg(format!("/c {}", script)).spawn()
    }

    #[test]
    fn a_new_build_that_dies_before_it_is_up_is_rolled_back() {
        let (root, pkg, dir) = setup("watch-crash");
        let done = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap();
        write_pending(&dir, "9.9.9", &done);
        let starts = std::cell::Cell::new(0);
        // the "new build" crashes at once (exit 3); the second start is the old build coming back
        let out = watch_new_build(&dir, || { starts.set(starts.get() + 1); cmd("exit 3") }, Duration::from_secs(20));
        assert_eq!(out, Watch::RolledBack("9.9.9".into()));
        assert_eq!(starts.get(), 2, "the old build is started again");
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "old exe");
        assert_eq!(fs::read_to_string(dir.join(ROLLED_BACK)).unwrap(), "9.9.9");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn a_new_build_that_comes_up_stays() {
        let (root, pkg, dir) = setup("watch-ok");
        let done = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap();
        write_pending(&dir, "9.9.9", &done);
        // the "new build" reaches its first tick (removes the marker, as confirm_update does) and runs on
        let marker = dir.join(PENDING);
        let script = format!("ping -n 2 127.0.0.1 >nul & del /q \"{}\" & ping -n 3 127.0.0.1 >nul", marker.display());
        let out = watch_new_build(&dir, || cmd(&script), Duration::from_secs(20));
        assert_eq!(out, Watch::Confirmed);
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "new exe");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn a_new_build_that_quits_cleanly_is_not_rolled_back() {
        let (root, pkg, dir) = setup("watch-quit");
        let done = swap_in(&pkg, &pkg.join("FluxIsland.exe"), &dir, &dir.join("FluxIsland.exe")).unwrap();
        write_pending(&dir, "9.9.9", &done);
        assert_eq!(watch_new_build(&dir, || cmd("exit 0"), Duration::from_secs(20)), Watch::QuitCleanly);
        assert_eq!(fs::read_to_string(dir.join("FluxIsland.exe")).unwrap(), "new exe");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn versions_compare_by_number_not_by_text() {
        // 2.10.0 is the first two-digit minor: compared as text it would sort below 2.9.0, and
        // nobody on 2.9.x would ever be offered it
        assert!(is_newer("2.10.0", "2.9.0"));
        assert!(!is_newer("2.9.0", "2.10.0"));
        assert!(!is_newer("2.10.0", "2.10.0"));
        assert!(is_newer("2.10.1", "2.10.0"));
        assert!(is_newer("3.0.0", "2.10.0"));
        // 3.0.0 reaching the last 2.x (a tag's `v` is gone before this: `parse_release`)
        assert!(is_newer("3.0.0", "2.13.0"));
        assert!(!is_newer("2.13.0", "3.0.0"));
    }
}
