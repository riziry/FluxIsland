//! An extension's helper program: the part of an extension in any language (Python, Node, a
//! compiled .exe …), for what QML can't do (read files, run programs, talk to a device). Its
//! manifest names it: `"helper": { "run": "node helper.js", "start": "open" }`.
//!
//! The island starts it in the extension's folder, without a console window, and the two talk in
//! JSON lines (one JSON object per line, UTF-8) over its stdin and stdout:
//!
//! ```text
//! island → helper   {"type":"hello","api":1,"id":"…","settings":{…},"data":{…}}   (first)
//!                   {"type":"settings","settings":{…}}                             (they changed)
//!                   {"type":"message","name":"…","data":…}                         (ext.send)
//!                   {"type":"visible","value":true|false}                          (its page / window / game)
//! helper → island   {"type":"state","data":{…}}           ext.state becomes this
//!                   {"type":"patch","data":{…}}           …or these keys of it change
//!                   {"type":"message","name":"…","data":…} ext.message(name, data) in its QML
//!                   {"type":"toast","title":"…","subtitle":"…"} · {"type":"notify","title":"…","body":"…"}
//!                   {"type":"store","key":"…","value":…}  kept between runs (ext.store)
//!                   {"type":"log","text":"…"}             a line in its log (Settings) and error.log
//! ```
//!
//! What it prints on stderr goes to its log and error.log too. Reading its output happens on a thread of its
//! own that blocks until a line comes (no polling); writing to it, on another (a helper that stops
//! reading can't hold up the island).

use crate::services::{AppEvent, EventSink};
use serde_json::Value;
use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::{Child, Command, Stdio};
use std::sync::mpsc;
use std::thread;
use std::time::{Duration, Instant};

const CREATE_NO_WINDOW: u32 = 0x0800_0000;
/// A line longer than this from a helper is cut (and its JSON then won't read: it's dropped).
const MAX_LINE: usize = 256 * 1024;
/// What the island keeps of one helper's stderr per run (the rest isn't logged).
const MAX_ERR_LINES: usize = 200;

/// `node helper.js --x` → ("node", "helper.js --x"); a quoted program keeps its spaces.
pub fn split_command(line: &str) -> (String, String) {
    let l = line.trim();
    if let Some(rest) = l.strip_prefix('"') {
        if let Some(end) = rest.find('"') {
            return (rest[..end].to_string(), rest[end + 1..].trim().to_string());
        }
    }
    match l.split_once(char::is_whitespace) {
        Some((a, b)) => (a.to_string(), b.trim().to_string()),
        None => (l.to_string(), String::new()),
    }
}

struct Running {
    gen: u64,
    child: Child,
    /// lines for its stdin (a writer thread takes them)
    tx: mpsc::Sender<String>,
}

/// The helper programs that run, one per extension at most.
#[derive(Default)]
pub struct Helpers {
    running: HashMap<String, Running>,
    next_gen: u64,
    /// when each one stopped by itself lately (one that keeps stopping is given up on)
    crashes: HashMap<String, Vec<Instant>>,
    given_up: std::collections::HashSet<String>,
    /// the island is quitting: nothing starts any more
    closed: bool,
}

impl Helpers {
    /// The island quits: every helper stops, and none starts again (a tick after quit would).
    pub fn close(&mut self) {
        self.closed = true;
        self.stop_all();
    }
    pub fn is_running(&self, id: &str) -> bool {
        self.running.contains_key(id)
    }

    /// The generation of the one running for `id` (lines from an older run are stale).
    pub fn current_gen(&self, id: &str) -> Option<u64> {
        self.running.get(id).map(|r| r.gen)
    }

    pub fn given_up(&self, id: &str) -> bool {
        self.given_up.contains(id)
    }

    /// Not started again (it couldn't start at all) until forgiven.
    pub fn give_up(&mut self, id: &str) {
        self.given_up.insert(id.to_string());
    }

    pub fn any_running(&self) -> bool {
        !self.running.is_empty()
    }

    pub fn running_ids(&self) -> Vec<String> {
        self.running.keys().cloned().collect()
    }

    /// Tried again (its files changed, or it was turned off and on): it gets another chance.
    pub fn forgive(&mut self, id: &str) {
        self.given_up.remove(id);
        self.crashes.remove(id);
    }

    /// Starts `run` in `dir` for extension `id`, and says `hello`. A program named in the folder
    /// (`helper.exe`, `bin\tool.exe`) is that file; otherwise it's looked for on PATH (`node`,
    /// `python`).
    pub fn start(&mut self, id: &str, dir: &Path, run: &str, hello: &Value, sink: &EventSink) -> Result<(), String> {
        if self.running.contains_key(id) || self.closed {
            return Ok(());
        }
        let (prog, args) = split_command(run);
        if prog.is_empty() {
            return Err("its `run` is empty".into());
        }
        let local = dir.join(&prog);
        let program = if local.is_file() { local.to_string_lossy().into_owned() } else { prog.clone() };
        let mut cmd = Command::new(&program);
        if !args.is_empty() {
            cmd.raw_arg(&args);
        }
        cmd.current_dir(dir)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .creation_flags(CREATE_NO_WINDOW)
            .env("FLUX_EXTENSION", id);
        let mut child = cmd.spawn().map_err(|e| format!("couldn't start `{}`: {}", prog, e))?;
        self.next_gen += 1;
        let gen = self.next_gen;

        // stdin: a writer thread, fed by a channel (ends when the channel or the pipe closes)
        let (tx, rx) = mpsc::channel::<String>();
        if let Some(mut stdin) = child.stdin.take() {
            let _ = thread::Builder::new().name(format!("ext-{}-in", id)).spawn(move || {
                for line in rx {
                    if stdin.write_all(line.as_bytes()).and_then(|_| stdin.write_all(b"\n")).and_then(|_| stdin.flush()).is_err() {
                        break;
                    }
                }
            });
        }
        // stdout: its lines, as events; its end means it stopped
        if let Some(stdout) = child.stdout.take() {
            let sink = sink.clone();
            let ext = id.to_string();
            let _ = thread::Builder::new().name(format!("ext-{}-out", id)).spawn(move || {
                let mut reader = BufReader::new(stdout);
                let mut buf = Vec::new();
                loop {
                    buf.clear();
                    match reader.read_until(b'\n', &mut buf) {
                        Ok(0) | Err(_) => break,
                        Ok(_) => {
                            buf.truncate(MAX_LINE);
                            let line = String::from_utf8_lossy(&buf).trim().to_string();
                            if !line.is_empty() {
                                sink.send(AppEvent::ExtHelperLine { id: ext.clone(), gen, line });
                            }
                        }
                    }
                }
                sink.send(AppEvent::ExtHelperExited { id: ext, gen });
            });
        }
        // stderr: into error.log and its log in Settings (the first lines of each run)
        if let Some(stderr) = child.stderr.take() {
            let ext = id.to_string();
            let sink = sink.clone();
            let _ = thread::Builder::new().name(format!("ext-{}-err", id)).spawn(move || {
                let reader = BufReader::new(stderr);
                for (n, line) in reader.lines().enumerate() {
                    let Ok(line) = line else { break };
                    let line = line.trim_end().to_string();
                    if n < MAX_ERR_LINES {
                        crate::app_info::log_write(&format!("extension {} helper: {}", ext, line));
                        sink.send(AppEvent::ExtHelperStderr { id: ext.clone(), line });
                    } else if n == MAX_ERR_LINES {
                        crate::app_info::log_write(&format!("extension {} helper: (more not logged)", ext));
                        sink.send(AppEvent::ExtHelperStderr { id: ext.clone(), line: "(more not logged)".into() });
                    }
                }
            });
        }
        let r = Running { gen, child, tx };
        let _ = r.tx.send(hello.to_string());
        self.running.insert(id.to_string(), r);
        Ok(())
    }

    /// One JSON line to it. False when it isn't running.
    pub fn send(&self, id: &str, msg: &Value) -> bool {
        match self.running.get(id) {
            Some(r) => r.tx.send(msg.to_string()).is_ok(),
            None => false,
        }
    }

    /// Stops it (and anything it started).
    pub fn stop(&mut self, id: &str) {
        if let Some(mut r) = self.running.remove(id) {
            crate::proc::kill_tree(r.child.id());
            let _ = r.child.kill();
            let _ = r.child.wait();
        }
    }

    pub fn stop_all(&mut self) {
        let ids: Vec<String> = self.running.keys().cloned().collect();
        for id in ids {
            self.stop(&id);
        }
    }

    /// Its output ended (`gen`: which run). True when it was the one running: it stopped by
    /// itself. The `allowed`-th stop within a minute (its manifest's `restarts`, 3 by default)
    /// gives up on it (until its files change or it's turned on again); the second value says so.
    pub fn exited(&mut self, id: &str, gen: u64, now: Instant, allowed: usize) -> (bool, bool) {
        if self.running.get(id).map(|r| r.gen) != Some(gen) {
            return (false, false);
        }
        if let Some(mut r) = self.running.remove(id) {
            let _ = r.child.wait();
        }
        let times = self.crashes.entry(id.to_string()).or_default();
        times.retain(|t| now.duration_since(*t) < Duration::from_secs(60));
        times.push(now);
        let give_up = times.len() >= allowed.max(1);
        if give_up {
            self.given_up.insert(id.to_string());
        }
        (true, give_up)
    }
}

impl Drop for Helpers {
    fn drop(&mut self) {
        self.stop_all();
    }
}

/// What a helper said, read from one of its lines.
#[derive(Debug, PartialEq)]
pub enum FromHelper {
    State(Value),
    Patch(serde_json::Map<String, Value>),
    Message(String, Value),
    Toast { title: String, subtitle: String, glyph: String },
    Notify { title: String, body: String },
    Store(String, Value),
    Log(String),
}

/// One line from a helper: what it says, or why it can't be read.
pub fn read_line(line: &str) -> Result<FromHelper, String> {
    let v: Value = serde_json::from_str(line).map_err(|_| format!("not a JSON line: {}", line.chars().take(120).collect::<String>()))?;
    let s = |k: &str| v.get(k).and_then(|x| x.as_str()).unwrap_or("").to_string();
    match v.get("type").and_then(|t| t.as_str()).unwrap_or("") {
        "state" => Ok(FromHelper::State(v.get("data").cloned().filter(|d| d.is_object()).unwrap_or_else(|| Value::Object(Default::default())))),
        "patch" => match v.get("data").and_then(|d| d.as_object()) {
            Some(o) => Ok(FromHelper::Patch(o.clone())),
            None => Err("a patch needs an object in `data`".into()),
        },
        "message" => Ok(FromHelper::Message(s("name"), v.get("data").cloned().unwrap_or(Value::Null))),
        "toast" => Ok(FromHelper::Toast { title: s("title"), subtitle: s("subtitle"), glyph: s("glyph") }),
        "notify" => Ok(FromHelper::Notify { title: s("title"), body: s("body") }),
        "store" => Ok(FromHelper::Store(s("key"), v.get("value").cloned().unwrap_or(Value::Null))),
        "log" => Ok(FromHelper::Log(s("text"))),
        other => Err(format!("unknown `type`: {}", other)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn commands_and_lines_read_as_meant() {
        assert_eq!(split_command("node helper.js --fast"), ("node".into(), "helper.js --fast".into()));
        assert_eq!(split_command(r#""C:\My Tools\h.exe" a b"#), (r"C:\My Tools\h.exe".into(), "a b".into()));
        assert_eq!(split_command("helper.exe"), ("helper.exe".into(), "".into()));
        assert_eq!(read_line(r#"{"type":"state","data":{"n":1}}"#), Ok(FromHelper::State(json!({"n":1}))));
        assert!(matches!(read_line(r#"{"type":"patch","data":{"n":2}}"#), Ok(FromHelper::Patch(_))));
        assert_eq!(read_line(r#"{"type":"message","name":"hi","data":[1]}"#), Ok(FromHelper::Message("hi".into(), json!([1]))));
        assert_eq!(read_line(r#"{"type":"store","key":"k","value":3}"#), Ok(FromHelper::Store("k".into(), json!(3))));
        assert!(read_line("hello").is_err());
        assert!(read_line(r#"{"type":"dance"}"#).is_err());
        assert!(read_line(r#"{"type":"patch","data":5}"#).is_err());
    }

    /// A real helper (Windows' own cmd.exe, so the test needs nothing installed): it's started in
    /// its folder, hears the hello, answers on stdout, and is stopped.
    #[test]
    fn a_helper_runs_answers_and_stops() {
        let dir = std::env::temp_dir().join(format!("flux-ext-helper-{}", std::process::id()));
        let _ = std::fs::create_dir_all(&dir);
        // reads one line (the hello), then prints a state line, then waits for more input
        std::fs::write(dir.join("h.cmd"), "@echo off\r\nset /p HELLO=\r\necho {\"type\":\"state\",\"data\":{\"ok\":true}}\r\nset /p NEXT=\r\n").unwrap();
        let (tx, rx) = std::sync::mpsc::channel();
        let sink = EventSink::new(tx);
        let mut h = Helpers::default();
        // (the script by its full path: cmd may be told not to look in the current folder)
        let run = format!("cmd /c \"{}\"", dir.join("h.cmd").display());
        h.start("demo", &dir, &run, &json!({"type":"hello"}), &sink).expect("started");
        assert!(h.is_running("demo"));
        let gen = h.current_gen("demo").unwrap();
        let mut got = None;
        let deadline = Instant::now() + Duration::from_secs(10);
        while Instant::now() < deadline && got.is_none() {
            if let Ok(AppEvent::ExtHelperLine { id, gen: g, line }) = rx.recv_timeout(Duration::from_millis(200)) {
                assert_eq!((id.as_str(), g), ("demo", gen));
                got = Some(read_line(&line));
            }
        }
        assert_eq!(got, Some(Ok(FromHelper::State(json!({"ok": true})))));
        h.stop("demo");
        assert!(!h.is_running("demo"));
        // a stale end of an old run changes nothing
        assert_eq!(h.exited("demo", gen, Instant::now(), 3), (false, false));
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn one_that_keeps_stopping_is_given_up_on() {
        let dir = std::env::temp_dir().join(format!("flux-ext-helper-crash-{}", std::process::id()));
        let _ = std::fs::create_dir_all(&dir);
        let (tx, _rx) = std::sync::mpsc::channel();
        let sink = EventSink::new(tx);
        let mut h = Helpers::default();
        let now = Instant::now();
        let mut last = (false, false);
        for _ in 0..3 {
            h.start("x", &dir, "cmd /c exit 1", &json!({}), &sink).unwrap();
            let g = h.current_gen("x").unwrap();
            last = h.exited("x", g, now, 3);
        }
        assert_eq!(last, (true, true));
        assert!(h.given_up("x"));
        h.forgive("x");
        assert!(!h.given_up("x"));
        // its manifest allows more (helper.restarts): the third stop isn't the last
        for i in 0..3 {
            h.start("x", &dir, "cmd /c exit 1", &json!({}), &sink).unwrap();
            let g = h.current_gen("x").unwrap();
            assert_eq!(h.exited("x", g, now, 5), (true, false), "stop {}", i + 1);
        }
        let _ = std::fs::remove_dir_all(&dir);
    }
}
