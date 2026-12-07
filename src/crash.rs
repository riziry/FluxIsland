//! Crash handling: what happened is written down before the process goes, and said once at the
//! next start.
//!
//! - A Rust panic (release builds abort on one) is logged with its thread and the line it came from.
//! - A native crash (an access violation in Qt, the bridge, a hook another app injected …) is
//!   logged with its code and the module it happened in, and a small minidump goes to
//!   `%APPDATA%\FluxIsland\crashes\` (the newest few are kept) for whoever debugs it.
//! - Either one leaves `last-crash.txt`; the next start shows a note and removes it.
//! - Windows brings the island back after a crash (RegisterApplicationRestart): Windows Error
//!   Reporting does it, and only for a process that ran at least a minute, so a build that
//!   crashes as it starts can't loop.

use crate::app_info::{data_dir, log_write, VERSION};
use chrono::Local;
use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::OnceLock;
use std::time::{Duration, SystemTime};
use windows::core::PCWSTR;
use windows::Win32::Foundation::{GENERIC_WRITE, HANDLE, HMODULE};
use windows::Win32::Storage::FileSystem::{CreateFileW, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, FILE_SHARE_NONE};
use windows::Win32::System::Diagnostics::Debug::{
    MiniDumpNormal, MiniDumpWithIndirectlyReferencedMemory, MiniDumpWriteDump, SetUnhandledExceptionFilter,
    EXCEPTION_POINTERS, LPTOP_LEVEL_EXCEPTION_FILTER, MINIDUMP_EXCEPTION_INFORMATION, MINIDUMP_TYPE,
};
use windows::Win32::System::LibraryLoader::{
    GetModuleFileNameW, GetModuleHandleExW, GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
    GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
};
use windows::Win32::System::Recovery::{RegisterApplicationRestart, RESTART_NO_PATCH, RESTART_NO_REBOOT};
use windows::Win32::System::Threading::{GetCurrentProcess, GetCurrentProcessId, GetCurrentThreadId};

/// Left by a crash, read (and removed) by the next start.
const MARKER: &str = "last-crash.txt";
/// How many minidumps are kept.
const KEEP_DUMPS: usize = 3;
/// EXCEPTION_CONTINUE_EXECUTION: the exception was dealt with, the program goes on.
const CONTINUE_EXECUTION: i32 = -1;

/// The filter that was there before ours (the C runtime's): asked first.
static PREVIOUS: OnceLock<LPTOP_LEVEL_EXCEPTION_FILTER> = OnceLock::new();
/// A crash while handling a crash is not written down twice.
static HANDLING: AtomicBool = AtomicBool::new(false);
/// The thread `install` ran on: the main one (it has no name: main.rs is the entry point itself).
static MAIN_THREAD: OnceLock<std::thread::ThreadId> = OnceLock::new();

/// First thing in `main`.
pub fn install() {
    let _ = MAIN_THREAD.set(std::thread::current().id());
    let default_hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        let msg = info
            .payload()
            .downcast_ref::<&str>()
            .map(|s| s.to_string())
            .or_else(|| info.payload().downcast_ref::<String>().cloned())
            .unwrap_or_else(|| "(no message)".to_string());
        let place = info
            .location()
            .map(|l| format!("{}:{}", l.file(), l.line()))
            .unwrap_or_else(|| "an unknown place".to_string());
        let cur = std::thread::current();
        let thread = match cur.name() {
            Some(n) => n.to_string(),
            None if MAIN_THREAD.get() == Some(&cur.id()) => "main".to_string(),
            None => "unnamed".to_string(),
        };
        let line = format!("PANIC v{} in thread '{}' at {}: {}", VERSION, thread, place, msg);
        log_write(&line);
        write_marker(&line);
        // (a debug build's console still gets the usual message)
        default_hook(info);
    }));
    unsafe {
        let prev = SetUnhandledExceptionFilter(Some(on_native_crash));
        let _ = PREVIOUS.set(prev);
    }
    register_restart();
}

/// `FLUX_DEBUG=1 FluxIsland.exe --crash-test panic|native`: crashes on purpose, to check what the
/// handling leaves (error.log, a minidump, the note at the next start). No Windows error dialog.
pub fn crash_test(kind: &str) -> ! {
    use windows::Win32::System::Diagnostics::Debug::{SetErrorMode, SEM_FAILCRITICALERRORS, SEM_NOGPFAULTERRORBOX};
    unsafe {
        SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
    }
    if kind == "native" {
        // an access violation, as a bad pointer in native code would cause
        unsafe { std::ptr::write_volatile(8 as *mut u32, 1) };
    }
    panic!("crash test ({})", kind);
}

/// Windows starts the island again after a crash (or a hang the user closes), the way it was
/// started: quietly. Not after Windows updates or a reboot: starting with Windows covers those.
fn register_restart() {
    let args: Vec<u16> = "--silent --restart\0".encode_utf16().collect();
    unsafe {
        let _ = RegisterApplicationRestart(PCWSTR(args.as_ptr()), RESTART_NO_PATCH | RESTART_NO_REBOOT);
    }
}

unsafe extern "system" fn on_native_crash(info: *const EXCEPTION_POINTERS) -> i32 {
    // the runtime's own filter first: some exceptions it settles, and then nothing crashed
    let mut verdict = 0; // EXCEPTION_CONTINUE_SEARCH: on to Windows Error Reporting
    if let Some(Some(prev)) = PREVIOUS.get() {
        verdict = prev(info);
        if verdict == CONTINUE_EXECUTION {
            return verdict;
        }
    }
    if HANDLING.swap(true, Ordering::SeqCst) {
        return verdict;
    }
    let (code, addr) = if info.is_null() || (*info).ExceptionRecord.is_null() {
        (0u32, 0usize)
    } else {
        let rec = &*(*info).ExceptionRecord;
        (rec.ExceptionCode.0 as u32, rec.ExceptionAddress as usize)
    };
    let module = module_at(addr);
    let mut line = format!(
        "CRASH v{}: exception {:#010X} ({}) at {:#x} in {}",
        VERSION,
        code,
        exception_name(code),
        addr,
        module
    );
    if let Some(dump) = write_minidump(info) {
        line.push_str(&format!(" · minidump: {}", dump.display()));
    }
    log_write(&line);
    write_marker(&line);
    verdict
}

/// The file name of the module `addr` is in ("Qt6Quick.dll"), or "?".
fn module_at(addr: usize) -> String {
    if addr == 0 {
        return "?".to_string();
    }
    unsafe {
        let mut m = HMODULE::default();
        let flags = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
        if GetModuleHandleExW(flags, PCWSTR(addr as *const u16), &mut m).is_err() {
            return "?".to_string();
        }
        let mut buf = [0u16; 520];
        let n = GetModuleFileNameW(m, &mut buf) as usize;
        let path = String::from_utf16_lossy(&buf[..n.min(buf.len())]);
        let name = path.rsplit('\\').next().unwrap_or(&path).to_string();
        format!("{} (+{:#x})", name, addr.wrapping_sub(m.0 as usize))
    }
}

fn exception_name(code: u32) -> &'static str {
    match code {
        0xC000_0005 => "access violation",
        0xC000_00FD => "stack overflow",
        0xC000_0094 => "integer divide by zero",
        0xC000_001D => "illegal instruction",
        0xC000_0409 => "fail-fast / buffer overrun",
        0xC000_0374 => "heap corruption",
        0xE06D_7363 => "unhandled C++ exception",
        0x8000_0003 => "breakpoint",
        _ => "exception",
    }
}

fn crash_dir() -> PathBuf {
    data_dir().join("crashes")
}

/// A small minidump (threads, stacks, the memory they point at) for whoever debugs the crash.
unsafe fn write_minidump(info: *const EXCEPTION_POINTERS) -> Option<PathBuf> {
    let dir = crash_dir();
    let _ = fs::create_dir_all(&dir);
    prune_dumps(&dir, KEEP_DUMPS.saturating_sub(1));
    let path = dir.join(format!(
        "FluxIsland-{}-{}.dmp",
        VERSION,
        Local::now().format("%Y%m%d-%H%M%S")
    ));
    let wide: Vec<u16> = path.as_os_str().to_string_lossy().encode_utf16().chain(Some(0)).collect();
    let file: HANDLE = CreateFileW(
        PCWSTR(wide.as_ptr()),
        GENERIC_WRITE.0,
        FILE_SHARE_NONE,
        None,
        CREATE_ALWAYS,
        FILE_ATTRIBUTE_NORMAL,
        None,
    )
    .ok()?;
    let exc = MINIDUMP_EXCEPTION_INFORMATION {
        ThreadId: GetCurrentThreadId(),
        ExceptionPointers: info as *mut EXCEPTION_POINTERS,
        ClientPointers: false.into(),
    };
    let kind = MINIDUMP_TYPE(MiniDumpNormal.0 | MiniDumpWithIndirectlyReferencedMemory.0);
    let ok = MiniDumpWriteDump(
        GetCurrentProcess(),
        GetCurrentProcessId(),
        file,
        kind,
        if info.is_null() { None } else { Some(&exc) },
        None,
        None,
    )
    .is_ok();
    let _ = windows::Win32::Foundation::CloseHandle(file);
    if ok {
        Some(path)
    } else {
        let _ = fs::remove_file(&path);
        None
    }
}

/// Keeps the newest `keep` dumps in `dir`.
fn prune_dumps(dir: &std::path::Path, keep: usize) {
    let Ok(rd) = fs::read_dir(dir) else { return };
    let mut dumps: Vec<(SystemTime, PathBuf)> = rd
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().map_or(false, |x| x.eq_ignore_ascii_case("dmp")))
        .map(|p| (fs::metadata(&p).and_then(|m| m.modified()).unwrap_or(SystemTime::UNIX_EPOCH), p))
        .collect();
    dumps.sort_by(|a, b| b.0.cmp(&a.0));
    for (_, p) in dumps.into_iter().skip(keep) {
        let _ = fs::remove_file(p);
    }
}

fn write_marker(line: &str) {
    let dir = data_dir();
    let _ = fs::create_dir_all(&dir);
    let _ = fs::write(
        dir.join(MARKER),
        format!("{}\r\n{}\r\n", Local::now().format("%Y-%m-%d %H:%M"), line),
    );
}

/// The last crash, if the island crashed since it last started (and not long ago): when, and
/// what. Reading it removes it, so it's told once.
pub fn take_last_crash() -> Option<(String, String)> {
    let path = data_dir().join(MARKER);
    let text = fs::read_to_string(&path).ok()?;
    let age = fs::metadata(&path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| SystemTime::now().duration_since(t).ok())
        .unwrap_or_default();
    let _ = fs::remove_file(&path);
    // a week-old crash from before a long break isn't news
    if age > Duration::from_secs(3 * 24 * 3600) {
        return None;
    }
    let mut lines = text.lines();
    let when = lines.next().unwrap_or("").trim().to_string();
    let what = lines.next().unwrap_or("").trim().to_string();
    Some((when, what))
}

/// "16:42" for today, "Dec 6, 16:42" otherwise: for the note.
pub fn friendly_when(stamp: &str) -> String {
    let today = Local::now().format("%Y-%m-%d").to_string();
    match stamp.split_once(' ') {
        Some((day, time)) if day == today => time.to_string(),
        Some((day, time)) => chrono::NaiveDate::parse_from_str(day, "%Y-%m-%d")
            .map(|d| format!("{}, {}", d.format("%b %-d"), time))
            .unwrap_or_else(|_| stamp.to_string()),
        None => stamp.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exception_codes_have_names() {
        assert_eq!(exception_name(0xC000_0005), "access violation");
        assert_eq!(exception_name(0xE06D_7363), "unhandled C++ exception");
        assert_eq!(exception_name(0x1234_5678), "exception");
    }

    #[test]
    fn the_module_of_an_address_in_this_exe_is_this_exe() {
        let here = module_at(the_module_of_an_address_in_this_exe_is_this_exe as fn() as usize);
        assert!(here.to_ascii_lowercase().contains(".exe"), "{}", here);
        assert_eq!(module_at(0), "?");
    }

    #[test]
    fn crash_times_read_short() {
        let today = Local::now().format("%Y-%m-%d").to_string();
        assert_eq!(friendly_when(&format!("{} 16:42", today)), "16:42");
        assert_eq!(friendly_when("2026-12-06 09:05"), "Dec 6, 09:05");
    }

    #[test]
    fn only_the_newest_dumps_are_kept() {
        let dir = std::env::temp_dir().join(format!("fi-dumps-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        for i in 0..5 {
            fs::write(dir.join(format!("d{}.dmp", i)), "x").unwrap();
            std::thread::sleep(Duration::from_millis(20));
        }
        fs::write(dir.join("notes.txt"), "kept: not a dump").unwrap();
        prune_dumps(&dir, 2);
        let mut left: Vec<String> = fs::read_dir(&dir)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .collect();
        left.sort();
        assert_eq!(left, vec!["d3.dmp", "d4.dmp", "notes.txt"]);
        let _ = fs::remove_dir_all(&dir);
    }
}
