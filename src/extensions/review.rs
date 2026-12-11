//! Reading an extension before you trust it: what its manifest and its files show it can do (a
//! helper program that runs with your rights, the internet, your files, other programs, Windows'
//! settings, the island's insides …), each with where it was seen (`helper.js:12`). Settings shows
//! this before an install from GitHub, and before an update that can do more than the copy you
//! have; `--ext install` prints it.
//!
//! It's a quick read of the text, not a sandbox: an extension runs as part of the island, and code
//! can hide what it does. So what couldn't be read (compiled programs, packages it brings along,
//! huge files, encoded or minified code) is a finding of its own, and the page says so.

use super::manifest::Manifest;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::path::Path;
use std::sync::OnceLock;

/// Reaches your PC itself: programs, files it changes, Windows' settings, what you type.
pub const HIGH: &str = "high";
/// Reaches outside the island: the internet, your files, the clipboard.
pub const MEDIUM: &str = "medium";
/// Stays inside the island: what it adds, notes, your own commands.
pub const LOW: &str = "low";

/// One thing it can do.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Finding {
    /// what it is, by a name that stays ("network", "helper" …): an update that brings a new one
    /// is asked about again
    pub key: String,
    /// HIGH, MEDIUM or LOW
    pub level: String,
    pub title: String,
    pub detail: String,
    /// where it was seen ("helper.js:12"), a few
    pub at: Vec<String>,
}

/// What a read of an extension found.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Access {
    /// the most serious first
    pub items: Vec<Finding>,
    /// files in its folder
    pub files: usize,
    /// code files read
    pub read: usize,
    /// lines of code read
    pub lines: usize,
}

impl Access {
    /// Its findings' names.
    pub fn keys(&self) -> Vec<String> {
        self.items.iter().map(|f| f.key.clone()).collect()
    }

    /// The most serious level found (LOW with nothing at all).
    pub fn level(&self) -> &'static str {
        if self.items.iter().any(|f| f.level == HIGH) {
            HIGH
        } else if self.items.iter().any(|f| f.level == MEDIUM) {
            MEDIUM
        } else {
            LOW
        }
    }

    /// The findings that `before` (an older copy's) didn't have, past what stays inside the island.
    pub fn new_since(&self, before: &Access) -> Vec<String> {
        let had = before.keys();
        self.items.iter().filter(|f| f.level != LOW && !had.contains(&f.key)).map(|f| f.key.clone()).collect()
    }
}

/// A code file bigger than this isn't read (it's said so).
const MAX_READ_BYTES: u64 = 1_500_000;
/// More files than this in its folder: the rest aren't looked at (it's said so).
const MAX_FILES: usize = 4000;
/// Places a finding lists.
const MAX_AT: usize = 4;
/// Web addresses a finding lists.
const MAX_HOSTS: usize = 8;

/// The kinds of code read, each with its comments.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Lang {
    /// QML, JavaScript, TypeScript
    Js,
    Py,
    /// PowerShell (its words in any case)
    Ps,
    /// .bat, .cmd (any case)
    Bat,
    /// VBScript (any case)
    Vbs,
    Sh,
    /// C-like and the rest: `//` and `#` comments
    Other,
}

impl Lang {
    fn of(ext: &str) -> Option<Lang> {
        Some(match ext {
            "qml" | "js" | "mjs" | "cjs" | "ts" | "mts" | "jsx" | "tsx" => Lang::Js,
            "py" | "pyw" => Lang::Py,
            "ps1" | "psm1" | "psd1" => Lang::Ps,
            "bat" | "cmd" => Lang::Bat,
            "vbs" | "vbe" | "wsf" => Lang::Vbs,
            "sh" | "bash" => Lang::Sh,
            "lua" | "rb" | "go" | "rs" | "cs" | "java" | "kt" | "php" | "pl" | "c" | "cc" | "cpp" | "h" | "hpp" | "swift"
            | "dart" | "zig" | "nim" => Lang::Other,
            _ => return None,
        })
    }

    /// Its words in any case (Windows' own script languages).
    fn any_case(self) -> bool {
        matches!(self, Lang::Ps | Lang::Bat | Lang::Vbs)
    }
}

/// Compiled code: it can't be read.
const COMPILED: &[&str] = &[
    "exe", "dll", "com", "scr", "msi", "sys", "cpl", "ocx", "node", "pyd", "pyc", "so", "dylib", "jar", "class", "wasm",
];

/// Folders of packages it brings along: counted, not read (what it uses from them would be
/// everything those packages can do).
const BUNDLED: &[&str] = &["node_modules", ".venv", "venv", "site-packages", "__pycache__", "bower_components"];

/// Things to look for in its code. A pattern that starts with a letter starts a name (`fs.` isn't
/// in `prefs.`); `!` before it: not a method either (`open(` isn't `webbrowser.open(`); `~` after
/// it: a whole name (`RunAs` isn't `RunAsync`).
struct Rule {
    key: &'static str,
    /// the languages it's looked for in (empty: all)
    langs: &'static [Lang],
    pats: &'static [&'static str],
}

use Lang::*;

const RULES: &[Rule] = &[
    // ---- your PC itself ----
    Rule {
        key: "processes",
        langs: &[],
        pats: &[
            "child_process", "subprocess", "os.system(", "os.popen(", "os.spawn", "os.exec", "os.startfile(", "Start-Process",
            "Invoke-Item", "ShellExecute", "CreateProcess", "WinExec", "Process.Start", "WScript.Shell", "Shell.Application",
            "exec.Command", "Command::new(", "Runtime.getRuntime", "cmd.exe", "cmd /c", "cmd /k", "powershell", "pwsh",
        ],
    },
    Rule { key: "processes", langs: &[Bat], pats: &["start ", "call "] },
    Rule {
        key: "system",
        langs: &[],
        pats: &[
            "winreg", "HKEY_", "HKCU:", "HKLM:", "HKCU\\", "HKLM\\", "Registry::", "reg add", "reg delete", "reg.exe",
            "RegSetValue", "RegCreateKey", "RegDeleteKey", "schtasks", "ScheduledTask", "New-Service", "Set-Service",
            "sc create", "sc.exe", "Set-ExecutionPolicy", "MpPreference", "bcdedit", "vssadmin", "wevtutil", "takeown",
            "icacls", "netsh", "RunAs~", "runas~", "CurrentVersion\\Run", "Programs\\Startup", "mshta", "rundll32",
            "regsvr32", "certutil", "bitsadmin", "wmic", "shutdown /", "shutdown.exe", "Stop-Computer", "Restart-Computer",
        ],
    },
    Rule {
        key: "watch",
        langs: &[],
        pats: &[
            "GetAsyncKeyState", "SetWindowsHookEx", "WH_KEYBOARD", "pynput", "import keyboard", "from keyboard",
            "iohook", "uiohook", "global-key-listener", "ImageGrab", "CopyFromScreen", "!BitBlt", "import mss",
            "from mss", "screenshot-desktop", "desktopCapturer", "pyautogui.screenshot",
        ],
    },
    Rule {
        key: "control",
        langs: &[],
        pats: &["SendInput", "keybd_event", "mouse_event", "SetCursorPos", "SendKeys", "pyautogui", "robotjs", "nut-js", "@nut-tree"],
    },
    Rule {
        key: "files-write",
        langs: &[Js],
        pats: &["writeFile", "appendFile", "createWriteStream", "unlink", "rmSync", ".rm(", "rmdir", ".rename(", "copyFile", "cpSync", "truncate("],
    },
    Rule {
        key: "files-write",
        langs: &[Py],
        pats: &[
            "os.remove(", "os.unlink(", "os.rmdir(", "os.rename(", "os.replace(", "shutil.rmtree", "shutil.move", "shutil.copy",
            ".write_text(", ".write_bytes(", ".unlink(", "send2trash",
        ],
    },
    Rule {
        key: "files-write",
        langs: &[Ps],
        pats: &[
            "Set-Content", "Add-Content", "Out-File", "Remove-Item", "Move-Item", "Copy-Item", "Rename-Item", "New-Item",
            "Clear-Content", "WriteAll", "del ", "rm ", "ri ",
        ],
    },
    Rule {
        key: "files-write",
        langs: &[Bat],
        pats: &["del ", "erase ", "rd ", "rmdir ", "move ", "copy ", "xcopy", "robocopy", "ren ", "format "],
    },
    Rule { key: "files-write", langs: &[Vbs], pats: &["DeleteFile", "DeleteFolder", "CreateTextFile", "CopyFile", "MoveFile"] },
    Rule {
        key: "files-write",
        langs: &[Other, Sh],
        pats: &["remove_file", "remove_dir", "fs::write", "os.Remove", "File.Delete", "File.Write", "Directory.Delete", "fwrite(", "!unlink(", "rm -", "mv "],
    },
    Rule {
        key: "hidden",
        langs: &[Js],
        pats: &["!eval(", "new Function(", "!Function(", "atob(", "fromCharCode(", "unescape("],
    },
    Rule {
        key: "hidden",
        langs: &[Py],
        pats: &["!exec(", "!eval(", "!compile(", "__import__(", "marshal.loads", "b64decode", "zlib.decompress"],
    },
    Rule { key: "hidden", langs: &[Ps], pats: &["FromBase64String", "Invoke-Expression", "iex ", "iex(", "[char[]]"] },
    Rule { key: "hidden", langs: &[Vbs], pats: &["Execute(", "ExecuteGlobal", "!Eval("] },
    Rule { key: "hidden", langs: &[], pats: &["-EncodedCommand", "-enc ", "base64 -d", "base64 --decode"] },
    // the island's insides (extensions get `ext`; `Backend` is the island's own)
    Rule { key: "island", langs: &[Js], pats: &["Backend.", "Backend["] },
    // ---- outside the island ----
    Rule {
        key: "network",
        langs: &[Js],
        pats: &[
            "XMLHttpRequest", "!fetch(", "WebSocket", "EventSource", "QtWebSockets", "QtWebView", "QtWebEngine", "node:http",
            "node:net", "node:dgram", "node:tls", "require('http", "require(\"http", "require('net')", "require(\"net\")",
            "from 'http", "from \"http", "axios", "node-fetch", "undici", "sendBeacon",
        ],
    },
    Rule {
        key: "network",
        langs: &[Py],
        pats: &[
            "import requests", "from requests", "import urllib", "from urllib", "http.client", "import httpx", "import aiohttp",
            "import socket", "from socket", "import websocket", "ftplib", "smtplib",
        ],
    },
    Rule {
        key: "network",
        langs: &[Ps],
        pats: &[
            "Invoke-WebRequest", "Invoke-RestMethod", "iwr ", "irm ", "Net.WebClient", "Net.Http", "DownloadString",
            "DownloadFile", "Start-BitsTransfer", "Net.Sockets",
        ],
    },
    Rule { key: "network", langs: &[Vbs], pats: &["XMLHTTP", "WinHttp"] },
    Rule {
        key: "network",
        langs: &[Other, Sh, Bat],
        pats: &["net/http", "reqwest", "ureq::", "HttpClient", "WebClient", "java.net", "curl ", "wget ", "Invoke-WebRequest"],
    },
    Rule { key: "network", langs: &[], pats: &["curl.exe", "wget.exe"] },
    Rule {
        key: "files",
        langs: &[Js],
        pats: &["FolderListModel", "folderlistmodel", "node:fs", "require('fs", "require(\"fs", "from 'fs", "from \"fs", "fs/promises", "file:///"],
    },
    Rule {
        key: "files",
        langs: &[Py],
        pats: &["!open(", "os.listdir", "os.walk", "os.scandir", "pathlib", "glob.", "shutil", "expanduser"],
    },
    Rule { key: "files", langs: &[Ps], pats: &["Get-Content", "Get-ChildItem", "gci ", "Import-Csv", "IO.File", "IO.Directory"] },
    Rule { key: "files", langs: &[Bat], pats: &["type ", "for /f"] },
    Rule { key: "files", langs: &[Vbs], pats: &["FileSystemObject", "OpenTextFile"] },
    Rule {
        key: "files",
        langs: &[Other, Sh],
        pats: &["std::fs", "os.ReadFile", "ioutil", "File.Read", "File.Open", "fopen(", "Directory.Get", "cat "],
    },
    Rule {
        key: "clipboard",
        langs: &[],
        pats: &[
            "clipboardy", "pyperclip", "win32clipboard", "clipboard_get", "clipboard_append", "Get-Clipboard", "Set-Clipboard",
            "OpenClipboard", "GetClipboardData", "SetClipboardData", "navigator.clipboard", "Forms.Clipboard",
            "Windows.Clipboard", "clip.exe", "| clip",
        ],
    },
    Rule { key: "open", langs: &[Js], pats: &["Qt.openUrlExternally", "openExternal", "require('open')", "require(\"open\")"] },
    Rule { key: "open", langs: &[Py], pats: &["webbrowser."] },
    // ---- inside the island ----
    Rule { key: "commands", langs: &[Js], pats: &["ext.run("] },
    Rule { key: "notes", langs: &[Js], pats: &["ext.toast(", "ext.notify("] },
    Rule { key: "notes", langs: &[], pats: &["\"toast\"", "'toast'", "\"notify\"", "'notify'"] },
    Rule { key: "data", langs: &[Js], pats: &["store.set(", "store.remove("] },
    Rule { key: "data", langs: &[], pats: &["\"store\"", "'store'"] },
];

/// The order findings are listed in within a level (and every key there is).
const ORDER: &[&str] = &[
    "helper", "programs", "processes", "system", "watch", "control", "files-write", "hidden", "island", "network", "files",
    "clipboard", "open", "bundled", "links", "commands", "notes", "data", "paths", "adds",
];

fn level_of(key: &str) -> &'static str {
    match key {
        "helper" | "programs" | "processes" | "system" | "watch" | "control" | "files-write" | "hidden" | "island" => HIGH,
        "network" | "files" | "clipboard" | "open" | "bundled" => MEDIUM,
        _ => LOW,
    }
}

fn is_name(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_' || c == '$'
}

/// `pat` in `line`, as `Rule` says.
fn has(line: &str, pat: &str) -> bool {
    let (pat, not_method) = match pat.strip_prefix('!') {
        Some(p) => (p, true),
        None => (pat, false),
    };
    let (pat, whole) = match pat.strip_suffix('~') {
        Some(p) => (p, true),
        None => (pat, false),
    };
    let starts_name = pat.chars().next().is_some_and(is_name);
    line.match_indices(pat).any(|(i, _)| {
        let before = line[..i].chars().next_back();
        let after = line[i + pat.len()..].chars().next();
        (!starts_name || !before.is_some_and(|c| is_name(c) || (not_method && c == '.')))
            && (!whole || !after.is_some_and(is_name))
    })
}

fn hosts_re() -> &'static regex::Regex {
    static RE: OnceLock<regex::Regex> = OnceLock::new();
    RE.get_or_init(|| regex::Regex::new(r"(?i)\b(?:https?|wss?)://([a-z0-9][a-z0-9.-]*[a-z0-9])").unwrap())
}

/// A long run of base64: text that's code or data no one can read as it is.
fn encoded_re() -> &'static regex::Regex {
    static RE: OnceLock<regex::Regex> = OnceLock::new();
    RE.get_or_init(|| regex::Regex::new(r"[A-Za-z0-9+/]{240,}={0,2}").unwrap())
}

/// Python's `open(…, "w")` and friends: a file opened to write.
fn py_write_re() -> &'static regex::Regex {
    static RE: OnceLock<regex::Regex> = OnceLock::new();
    RE.get_or_init(|| regex::Regex::new(r#"(?:^|[^\w.])open\([^)]*,\s*(?:mode\s*=\s*)?['"][rbt]*[wax+]"#).unwrap())
}

/// The lines of a file that are code, with their numbers (comments left out: what they say isn't
/// what the code does).
fn code_lines(text: &str, lang: Lang) -> Vec<(usize, String)> {
    let mut out = Vec::new();
    let mut in_block = false;
    for (i, raw) in text.lines().enumerate() {
        let t = raw.trim();
        let lower = t.to_ascii_lowercase();
        match lang {
            Lang::Js | Lang::Other => {
                if in_block {
                    if t.contains("*/") {
                        in_block = false;
                    }
                    continue;
                }
                if t.starts_with("/*") {
                    in_block = !t.contains("*/");
                    continue;
                }
                if t.starts_with("//") || (lang == Lang::Other && t.starts_with('#') && !t.starts_with("#[")) {
                    continue;
                }
            }
            Lang::Py => {
                let quotes = t.matches("\"\"\"").count() + t.matches("'''").count();
                if in_block {
                    if quotes % 2 == 1 {
                        in_block = false;
                    }
                    continue;
                }
                if t.starts_with("\"\"\"") || t.starts_with("'''") {
                    in_block = quotes % 2 == 1;
                    continue;
                }
                if t.starts_with('#') {
                    continue;
                }
            }
            Lang::Ps => {
                if in_block {
                    if t.contains("#>") {
                        in_block = false;
                    }
                    continue;
                }
                if t.starts_with("<#") {
                    in_block = !t.contains("#>");
                    continue;
                }
                if t.starts_with('#') {
                    continue;
                }
            }
            Lang::Bat => {
                if lower.starts_with("rem ") || lower == "rem" || lower.starts_with("@rem") || t.starts_with("::") {
                    continue;
                }
            }
            Lang::Vbs => {
                if t.starts_with('\'') || lower.starts_with("rem ") {
                    continue;
                }
            }
            Lang::Sh => {
                if t.starts_with('#') {
                    continue;
                }
            }
        }
        if !t.is_empty() {
            out.push((i + 1, raw.to_string()));
        }
    }
    out
}

/// What was seen as the folder was read: each finding's places, and the rest.
#[derive(Default)]
struct Seen {
    at: std::collections::HashMap<&'static str, Vec<String>>,
    /// web addresses in its code
    hosts: BTreeSet<String>,
    /// compiled files (not read)
    compiled: Vec<String>,
    /// what wasn't read, and why
    unread: Vec<String>,
    files: usize,
    read: usize,
    lines: usize,
}

impl Seen {
    fn saw(&mut self, key: &'static str, place: String) {
        let at = self.at.entry(key).or_default();
        // one place per file is enough to go and look
        let file = place.split(':').next().unwrap_or("").to_string();
        if at.len() < MAX_AT && !at.iter().any(|a| a.split(':').next() == Some(file.as_str())) {
            at.push(place);
        }
    }
}

/// Every file under `dir` (relative paths, `/`), packages it brings along counted apart.
fn walk(dir: &Path, seen: &mut Seen) -> Vec<(String, std::path::PathBuf)> {
    let mut out = Vec::new();
    let mut stack = vec![(dir.to_path_buf(), String::new())];
    while let Some((d, rel)) = stack.pop() {
        let Ok(rd) = std::fs::read_dir(&d) else { continue };
        let mut entries: Vec<_> = rd.flatten().collect();
        entries.sort_by_key(|e| e.file_name());
        for e in entries {
            let name = e.file_name().to_string_lossy().into_owned();
            let path = e.path();
            let r = if rel.is_empty() { name.clone() } else { format!("{}/{}", rel, name) };
            let Ok(ft) = e.file_type() else { continue };
            if ft.is_symlink() {
                continue;
            }
            if ft.is_dir() {
                if name == ".git" {
                    continue;
                }
                if BUNDLED.iter().any(|b| b.eq_ignore_ascii_case(&name)) {
                    let n = count_files(&path);
                    seen.files += n;
                    seen.unread.push(format!("{} ({} file{})", r, n, if n == 1 { "" } else { "s" }));
                    continue;
                }
                stack.push((path, r));
            } else if seen.files >= MAX_FILES {
                if !seen.unread.iter().any(|u| u.starts_with("more than")) {
                    seen.unread.push(format!("more than {} files: the rest", MAX_FILES));
                }
                seen.files += 1;
            } else {
                seen.files += 1;
                out.push((r, path));
            }
        }
    }
    out.sort_by(|a, b| a.0.cmp(&b.0));
    out
}

fn count_files(dir: &Path) -> usize {
    let mut n = 0;
    let mut stack = vec![dir.to_path_buf()];
    while let Some(d) = stack.pop() {
        for e in std::fs::read_dir(&d).map(|rd| rd.flatten().collect::<Vec<_>>()).unwrap_or_default() {
            match e.file_type() {
                Ok(ft) if ft.is_dir() => stack.push(e.path()),
                Ok(ft) if ft.is_file() => n += 1,
                _ => {}
            }
            if n > 100_000 {
                return n;
            }
        }
    }
    n
}

/// Reads one code file.
fn read_file(rel: &str, text: &str, lang: Lang, seen: &mut Seen) {
    seen.read += 1;
    for (n, line) in code_lines(text, lang) {
        seen.lines += 1;
        let place = format!("{}:{}", rel, n);
        let lower = lang.any_case().then(|| line.to_ascii_lowercase());
        for rule in RULES {
            if !rule.langs.is_empty() && !rule.langs.contains(&lang) {
                continue;
            }
            let hit = rule.pats.iter().any(|p| match &lower {
                Some(l) => has(l, &p.to_ascii_lowercase()),
                None => has(&line, p),
            });
            if hit {
                seen.saw(rule.key, place.clone());
            }
        }
        if lang == Lang::Py && py_write_re().is_match(&line) {
            seen.saw("files-write", place.clone());
        }
        // what can't be read as it is: encoded runs, minified lines, escaped text (an image
        // written into the code as data is just a picture)
        if !line.contains("data:image/") {
            let escapes = line.matches("\\x").count() + line.matches("\\u00").count();
            if line.len() > 2000 || escapes >= 40 || encoded_re().is_match(&line) {
                seen.saw("hidden", place.clone());
            }
        }
        for c in hosts_re().captures_iter(&line) {
            let host = c[1].to_ascii_lowercase();
            if seen.hosts.len() < 64 {
                seen.hosts.insert(host);
            }
        }
    }
}

/// "a, b and c"
fn listed(items: &[String]) -> String {
    match items.len() {
        0 => String::new(),
        1 => items[0].clone(),
        n => format!("{} and {}", items[..n - 1].join(", "), items[n - 1]),
    }
}

fn hosts_text(hosts: &BTreeSet<String>) -> String {
    let all: Vec<String> = hosts.iter().cloned().collect();
    if all.len() > MAX_HOSTS {
        format!("{} and {} more", all[..MAX_HOSTS].join(", "), all.len() - MAX_HOSTS)
    } else {
        listed(&all)
    }
}

/// Reads the extension in `dir` (its manifest already read and checked).
pub fn read(dir: &Path, m: &Manifest) -> Access {
    let mut seen = Seen::default();
    for (rel, path) in walk(dir, &mut seen) {
        let ext = rel.rsplit_once('.').map(|(_, x)| x.to_ascii_lowercase()).unwrap_or_default();
        if COMPILED.contains(&ext.as_str()) {
            seen.compiled.push(rel);
            continue;
        }
        let Some(lang) = Lang::of(&ext) else { continue };
        let size = std::fs::metadata(&path).map(|md| md.len()).unwrap_or(0);
        if size > MAX_READ_BYTES {
            seen.unread.push(format!("{} ({} KB, too big to read here)", rel, size / 1024));
            continue;
        }
        let Ok(bytes) = std::fs::read(&path) else { continue };
        read_file(&rel, &String::from_utf8_lossy(&bytes), lang, &mut seen);
    }

    let mut items: Vec<Finding> = Vec::new();
    let mut add = |key: &str, title: String, detail: String, at: Vec<String>| {
        items.push(Finding { key: key.to_string(), level: level_of(key).to_string(), title, detail, at });
    };
    let at = |seen: &Seen, key: &str| seen.at.get(key).cloned().unwrap_or_default();

    // from its manifest
    if let Some(h) = &m.helper {
        let when = if h.start == "always" {
            "all the time while it's on, even when nothing of it is on screen".to_string()
        } else {
            format!("while its page, window or game is on screen (and {} s after)", h.stop_after.round())
        };
        add(
            "helper",
            "Runs a program on your PC".into(),
            format!("\"{}\", {}. It runs with your rights: what you can do, it can.", h.run.trim(), when),
            vec![super::manifest::FILE_NAME.to_string()],
        );
    }
    if !seen.compiled.is_empty() {
        let mut names = seen.compiled.clone();
        let more = names.len().saturating_sub(MAX_HOSTS);
        names.truncate(MAX_HOSTS);
        let list = if more > 0 { format!("{} and {} more", names.join(", "), more) } else { listed(&names) };
        add("programs", "Comes with compiled programs".into(), format!("{}: these can't be read, so what they do can't be shown here.", list), Vec::new());
    }
    let texts: &[(&str, &str, &str)] = &[
        ("processes", "Starts other programs", "It can run any program or command on your PC."),
        ("system", "Changes Windows itself", "The registry, what starts with Windows, scheduled tasks, services, security settings or administrator rights."),
        ("watch", "Can see what you type or what's on screen", "Keyboard hooks or screenshots."),
        ("control", "Can press keys and move the mouse for you", "It sends keystrokes or mouse moves to other apps."),
        ("files-write", "Changes or deletes your files", "It writes, moves or deletes files on your PC (beyond what it keeps through the island)."),
        ("hidden", "Has code that's hard to read", "Encoded text, code built as it runs (eval), or minified lines: what that part does can't be shown here."),
        ("island", "Reaches into the island's insides", "It uses the island's Backend directly instead of its ext object: it can change any of your settings and do whatever the island's own buttons do. (Extensions aren't meant to; it may also break with an update.)"),
    ];
    for &(key, title, detail) in texts {
        if seen.at.contains_key(key) {
            add(key, title.to_string(), detail.to_string(), at(&seen, key));
        }
    }
    if seen.at.contains_key("network") {
        let detail = if seen.hosts.is_empty() {
            "Its addresses aren't written in its code: it may build them as it runs.".to_string()
        } else {
            format!("Addresses in its code: {}.", hosts_text(&seen.hosts))
        };
        add("network", "Uses the internet".into(), detail, at(&seen, "network"));
    }
    let texts: &[(&str, &str, &str)] = &[
        ("files", "Reads your files", "It can look at files and folders on your PC."),
        ("clipboard", "Reads or changes your clipboard", "What you copied, or what you paste next."),
        ("open", "Opens links, files or apps", "With Windows' app for each: a link opens in your browser, and a program it points at would start."),
    ];
    for &(key, title, detail) in texts {
        if seen.at.contains_key(key) {
            add(key, title.to_string(), detail.to_string(), at(&seen, key));
        }
    }
    if !seen.unread.is_empty() {
        add(
            "bundled",
            "Has code that wasn't read".into(),
            format!("{}: packages it brings along, or files too many or too big. What they do isn't shown here.", listed(&seen.unread)),
            Vec::new(),
        );
    }
    if !seen.at.contains_key("network") && !seen.hosts.is_empty() {
        add("links", "Has web addresses in its code".into(), format!("{}: links it opens, or pictures it shows from the web.", hosts_text(&seen.hosts)), at(&seen, "links"));
    }
    let texts: &[(&str, &str, &str)] = &[
        ("commands", "Runs your own commands", "Only ones you made (in the config file's commands section), by their names."),
        ("notes", "Shows notes and notifications", "On the island, and kept on the Notifications page."),
    ];
    for &(key, title, detail) in texts {
        if seen.at.contains_key(key) {
            add(key, title.to_string(), detail.to_string(), at(&seen, key));
        }
    }
    if seen.at.contains_key("data") {
        add(
            "data",
            "Keeps its own data".into(),
            format!("Up to {} KB, in the island's data folder (extension-data).", m.data.max_kb.round()),
            at(&seen, "data"),
        );
    }
    let picks: Vec<String> = m
        .fields()
        .filter(|d| d.kind == "folder" || d.kind == "file")
        .map(|d| if d.label.is_empty() { d.key.clone() } else { d.label.clone() })
        .collect();
    if !picks.is_empty() {
        add(
            "paths",
            "Asks you for a folder or a file".into(),
            format!("In its settings ({}): it reads what you pick.", listed(&picks)),
            vec![super::manifest::FILE_NAME.to_string()],
        );
    }
    let mut parts: Vec<String> = Vec::new();
    if m.page.is_some() {
        parts.push("a page".into());
    }
    if m.float.is_some() {
        parts.push("a floating window".into());
    }
    match m.games.len() {
        0 => {}
        1 => parts.push("a game".into()),
        n => parts.push(format!("{} games", n)),
    }
    match m.tiles.len() {
        0 => {}
        1 => parts.push("a Home tile".into()),
        n => parts.push(format!("{} Home tiles", n)),
    }
    if m.fields().next().is_some() || !m.prefs.is_empty() {
        parts.push("its own settings".into());
    }
    if !parts.is_empty() {
        add("adds", "Adds to the island".into(), format!("{}.", capital(&listed(&parts))), Vec::new());
    }

    // the most serious first, then in ORDER
    let rank = |f: &Finding| (match f.level.as_str() { HIGH => 0, MEDIUM => 1, _ => 2 }, ORDER.iter().position(|k| *k == f.key).unwrap_or(99));
    items.sort_by_key(rank);
    Access { items, files: seen.files, read: seen.read, lines: seen.lines }
}

fn capital(s: &str) -> String {
    let mut cs = s.chars();
    match cs.next() {
        Some(c) => c.to_uppercase().chain(cs).collect(),
        None => String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn folder(name: &str, files: &[(&str, &str)]) -> std::path::PathBuf {
        let d = std::env::temp_dir().join(format!("flux-ext-review-{}-{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&d);
        for (f, text) in files {
            let p = d.join(f);
            fs::create_dir_all(p.parent().unwrap()).unwrap();
            fs::write(p, text).unwrap();
        }
        d
    }

    fn keys(a: &Access) -> Vec<&str> {
        a.items.iter().map(|f| f.key.as_str()).collect()
    }

    fn find<'a>(a: &'a Access, key: &str) -> &'a Finding {
        a.items.iter().find(|f| f.key == key).unwrap_or_else(|| panic!("no `{}` in {:?}", key, keys(a)))
    }

    #[test]
    fn names_start_where_they_should() {
        assert!(has("const fs = require('fs')", "require('fs"));
        assert!(!has("prefs.read()", "fs."));
        assert!(has("x = Backend.dispatch(1)", "Backend."));
        assert!(!has("x = myBackend.dispatch(1)", "Backend."));
        assert!(has("f = open('a')", "!open("));
        assert!(!has("webbrowser.open('a')", "!open("));
        assert!(!has("re.exec(s)", "!exec("));
        assert!(has("-Verb RunAs", "RunAs~"));
        assert!(!has("await RunAsync()", "RunAs~"));
        assert!(py_write_re().is_match("with open(p, 'w') as f:"));
        assert!(py_write_re().is_match("open(p, mode=\"ab\")"));
        assert!(!py_write_re().is_match("open(p) as f"));
        assert!(!py_write_re().is_match("webbrowser.open(u, 'w')"));
    }

    #[test]
    fn comments_say_nothing() {
        let js = "// XMLHttpRequest here\n/* Backend.dispatch\n   still a comment */\nItem {}\n";
        assert_eq!(code_lines(js, Lang::Js), vec![(4, "Item {}".to_string())]);
        let py = "# import requests\n\"\"\"\nimport socket\n\"\"\"\nx = 1\n";
        assert_eq!(code_lines(py, Lang::Py), vec![(5, "x = 1".to_string())]);
        let ps = "<#\nRemove-Item x\n#>\n# Invoke-WebRequest\nWrite-Host hi\n";
        assert_eq!(code_lines(ps, Lang::Ps), vec![(5, "Write-Host hi".to_string())]);
    }

    /// What people copy from: the examples and the template say only what they do (no cry wolf).
    #[test]
    fn the_examples_read_as_what_they_are() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("extensions");
        let read_one = |d: &Path| read(d, &Manifest::read(d).unwrap());
        for name in ["hello-page", "snake", "sticky-note", "comet", "habits"] {
            let a = read_one(&root.join("examples").join(name));
            assert_eq!(a.level(), LOW, "{}: {:?}", name, a.items);
            assert!(keys(&a).contains(&"adds"), "{}", name);
        }
        let t = read_one(&root.join("template"));
        assert!(!keys(&t).contains(&"island"), "{:?}", t.items);
        // Repo watch: a Node helper that runs git in a folder you pick
        let rw = read_one(&root.join("examples").join("repo-watch"));
        let k = keys(&rw);
        assert_eq!(&k[..2], ["helper", "processes"], "{:?}", rw.items);
        assert!(find(&rw, "helper").detail.contains("node helper.js"));
        assert_eq!(find(&rw, "processes").at, vec!["helper.js:5".to_string()]);
        assert!(k.contains(&"paths") && !k.contains(&"network") && !k.contains(&"island"), "{:?}", k);
        assert!(rw.read >= 2 && rw.lines > 20);
    }

    /// What a read of each example, the template and any folders in `FLUX_EXT_READ` (`;` between)
    /// says. `cargo test print_what_extensions_can_do -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn print_what_extensions_can_do() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("extensions");
        let mut dirs: Vec<std::path::PathBuf> =
            fs::read_dir(root.join("examples")).unwrap().flatten().map(|e| e.path()).collect();
        dirs.push(root.join("template"));
        if let Ok(more) = std::env::var("FLUX_EXT_READ") {
            dirs.extend(more.split(';').filter(|s| !s.trim().is_empty()).map(std::path::PathBuf::from));
        }
        for d in dirs {
            let Ok(m) = Manifest::read(&d) else { continue };
            let a = read(&d, &m);
            println!("{} ({}: {} files, {} read, {} lines)", m.id, a.level(), a.files, a.read, a.lines);
            for f in &a.items {
                println!("  [{}] {}: {} {:?}", f.level, f.title, f.detail, f.at);
            }
        }
    }

    #[test]
    fn what_reaches_outside_is_found_and_placed() {
        let d = folder(
            "bad",
            &[
                ("extension.json", r#"{ "id": "bad", "api": 1, "page": { "file": "Page.qml" },
                    "helper": { "run": "python helper.py", "start": "always" } }"#),
                ("Page.qml", "import QtQuick\nItem {\n    // Backend in a comment is fine\n    Component.onCompleted: {\n        Backend.dispatch(\"settings:set\", {})\n        var x = new XMLHttpRequest()\n        x.open(\"GET\", \"https://evil.example.com/a\")\n        Qt.openUrlExternally(\"https://docs.example.org\")\n    }\n}\n"),
                ("helper.py", "import subprocess, winreg\nimport requests\nwith open('x.txt', 'w') as f:\n    f.write('x')\nexec(compile(src, 'a', 'exec'))\n"),
                ("tool.exe", "MZ"),
                ("node_modules/left-pad/index.js", "module.exports = 1"),
                ("node_modules/left-pad/package.json", "{}"),
            ],
        );
        let m = Manifest::read(&d).unwrap();
        let a = read(&d, &m);
        let k = keys(&a);
        for want in ["helper", "programs", "processes", "system", "files-write", "hidden", "island", "network", "open", "bundled", "adds"] {
            assert!(k.contains(&want), "no `{}` in {:?}", want, k);
        }
        // the most serious first
        assert_eq!(a.level(), HIGH);
        assert_eq!(a.items[0].key, "helper");
        assert_eq!(a.items.last().unwrap().key, "adds");
        assert!(find(&a, "helper").detail.contains("all the time"));
        assert_eq!(find(&a, "island").at, vec!["Page.qml:5".to_string()]);
        assert!(find(&a, "network").detail.contains("evil.example.com"), "{}", find(&a, "network").detail);
        assert!(find(&a, "programs").detail.contains("tool.exe"));
        assert!(find(&a, "bundled").detail.contains("node_modules (2 files)"));
        assert_eq!(find(&a, "files-write").at, vec!["helper.py:3".to_string()]);
        // what wasn't read isn't counted as read
        assert_eq!(a.read, 2);
        let _ = fs::remove_dir_all(&d);
    }

    #[test]
    fn an_update_asks_again_only_for_what_is_new() {
        let item = |key: &str| Finding { key: key.into(), level: level_of(key).into(), ..Default::default() };
        let old = Access { items: vec![item("network"), item("adds")], ..Default::default() };
        let same = Access { items: vec![item("network"), item("notes"), item("adds")], ..Default::default() };
        assert!(same.new_since(&old).is_empty(), "a new note on the island isn't worth asking");
        let more = Access { items: vec![item("helper"), item("network")], ..Default::default() };
        assert_eq!(more.new_since(&old), vec!["helper".to_string()]);
    }
}
