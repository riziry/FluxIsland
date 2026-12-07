//! Running a helper program and waiting for its answer, but never forever.
//!
//! `Command::output()` waits as long as the program takes; a CLI waiting on the network or on an
//! input nobody gives it would hold its caller (a status check, a service thread) for good. Here
//! the program gets `timeout`, then it and everything it started are stopped.

use std::io::Read;
use std::os::windows::process::CommandExt;
use std::process::{Command, ExitStatus, Stdio};
use std::sync::mpsc;
use std::thread;
use std::time::{Duration, Instant};

const CREATE_NO_WINDOW: u32 = 0x0800_0000;

pub struct Finished {
    pub status: ExitStatus,
    pub stdout: Vec<u8>,
    pub stderr: Vec<u8>,
}

impl Finished {
    pub fn stdout_text(&self) -> String {
        String::from_utf8_lossy(&self.stdout).into_owned()
    }
}

/// Runs `cmd` (no window, no input) and waits for it at most `timeout`. Its output comes back
/// once it has exited; a program still running at the deadline is stopped with its whole process
/// tree, and that's an error.
pub fn output_with_timeout(cmd: &mut Command, timeout: Duration) -> Result<Finished, String> {
    let mut child = cmd
        .creation_flags(CREATE_NO_WINDOW)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| e.to_string())?;

    // The pipes are read as the program writes, so a chatty one never blocks on a full pipe.
    let (tx_out, rx_out) = mpsc::channel();
    let (tx_err, rx_err) = mpsc::channel();
    if let Some(mut so) = child.stdout.take() {
        thread::spawn(move || {
            let mut buf = Vec::new();
            let _ = so.read_to_end(&mut buf);
            let _ = tx_out.send(buf);
        });
    }
    if let Some(mut se) = child.stderr.take() {
        thread::spawn(move || {
            let mut buf = Vec::new();
            let _ = se.read_to_end(&mut buf);
            let _ = tx_err.send(buf);
        });
    }

    let deadline = Instant::now() + timeout;
    let status = loop {
        match child.try_wait() {
            Ok(Some(st)) => break st,
            Ok(None) if Instant::now() >= deadline => {
                kill_tree(child.id());
                let _ = child.kill();
                let _ = child.wait();
                return Err(format!("still running after {} s, so it was stopped", timeout.as_secs_f32().round()));
            }
            Ok(None) => thread::sleep(Duration::from_millis(15)),
            Err(e) => return Err(e.to_string()),
        }
    };
    // A program can exit while something it started still holds its output open: what came
    // before that is kept, and the rest isn't waited for.
    let grace = Duration::from_millis(1500);
    Ok(Finished {
        status,
        stdout: rx_out.recv_timeout(grace).unwrap_or_default(),
        stderr: rx_err.recv_timeout(grace).unwrap_or_default(),
    })
}

/// Stops a process and every process it started (a CLI is often a script host with children).
pub fn kill_tree(pid: u32) {
    let _ = Command::new("taskkill")
        .args(["/T", "/F", "/PID", &pid.to_string()])
        .creation_flags(CREATE_NO_WINDOW)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_quick_program_answers() {
        let out = output_with_timeout(Command::new("cmd.exe").args(["/c", "echo hello"]), Duration::from_secs(10)).unwrap();
        assert!(out.status.success());
        assert_eq!(out.stdout_text().trim(), "hello");
    }

    #[test]
    fn a_program_that_hangs_is_stopped_at_the_deadline() {
        let t0 = Instant::now();
        // waits about 30 s if nobody stops it
        let res = output_with_timeout(Command::new("ping.exe").args(["-n", "31", "127.0.0.1"]), Duration::from_millis(600));
        let took = t0.elapsed();
        assert!(res.is_err(), "it should have been stopped");
        assert!(took < Duration::from_secs(8), "stopped after {:?}", took);
    }

    #[test]
    fn a_missing_program_is_an_error_not_a_hang() {
        assert!(output_with_timeout(&mut Command::new("no-such-program-fi.exe"), Duration::from_secs(5)).is_err());
    }
}
