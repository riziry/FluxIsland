#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
#![allow(dead_code)]
#![recursion_limit = "512"]
// The program's entry point is ours (`main` below), not the one rustc generates: see there.
#![cfg_attr(not(test), no_main)]

mod ai;
mod app_info;
mod clipboard;
mod compat;
mod config;
mod controller;
mod crash;
mod dragdrop;
mod extensions;
mod features;
mod games;
mod gfx;
mod installer;
mod ipc;
mod launcher;
mod lyrics;
mod markdown;
mod migrate;
mod motion;
mod physics;
mod proc;
mod qt;
mod services;
mod store;
mod theme;
mod updater;
mod weather;
mod whats_new;
mod when;
mod win_msg;

use controller::AppController;
use std::env;
use std::thread;
use std::time::Duration;
use store::Store;
use windows::core::w;
use windows::Win32::Foundation::{CloseHandle, GetLastError, ERROR_ALREADY_EXISTS};
use windows::Win32::System::Com::{CoInitializeEx, COINIT_APARTMENTTHREADED};
use windows::Win32::System::Threading::CreateMutexW;

/// The C entry point (what the C runtime calls), written here instead of letting rustc generate it.
///
/// 64-bit Windows finds the handlers for an exception by walking the stack with each function's
/// unwind table, and the `main` rustc generates on this target has none. Every native crash on the
/// main thread (where Qt runs) walks through it, so the walk failed there and Windows ended the
/// process before any handler ran: no line in error.log, no minidump (src/crash.rs). Debug builds
/// got away with it; the release build didn't. This one has a table like every other function.
///
/// (Without std's `lang_start`, the main thread has no name of its own: crash.rs names it.)
#[cfg(not(test))]
#[no_mangle]
pub extern "C" fn main(_argc: i32, _argv: *const *const u8) -> i32 {
    run();
    0
}

fn run() {
    app_info::mark_process_start();
    let args: Vec<String> = env::args().skip(1).collect();

    // 0. `--check-package <zip> [version]`: release.bat asks whether the updater would take a zip
    if let Some(pos) = args.iter().position(|a| a.eq_ignore_ascii_case("--check-package")) {
        let zip = args.get(pos + 1).map(std::path::PathBuf::from).unwrap_or_default();
        let ver = args.get(pos + 2).cloned().unwrap_or_default();
        std::process::exit(updater::check_package_cli(&zip, &ver));
    }

    // what a crash leaves behind is written down (error.log, a minidump, a note for the next start)
    crash::install();
    if env::var("FLUX_DEBUG").as_deref() == Ok("1") {
        if let Some(pos) = args.iter().position(|a| a.eq_ignore_ascii_case("--crash-test")) {
            crash::crash_test(args.get(pos + 1).map(String::as_str).unwrap_or("panic"));
        }
    }

    // 1. `--uninstall`
    if args.iter().any(|a| a.eq_ignore_ascii_case("--uninstall")) {
        installer::uninstall();
        return;
    }

    // 1b. `--install [--desktop | --no-desktop] [--no-startup]`: the setup wizard's Install step
    // without the UI. Copies this build (exe + Qt runtime + fonts) to %LOCALAPPDATA%\Programs\FluxIsland,
    // adds the Start menu entry and "Apps & features" entry, and (unless --no-startup) points
    // start-with-Windows at the installed copy. A desktop shortcut that's already there stays unless
    // --no-desktop. An install from before the rename (DynamicIsland) is moved over: its data folder
    // first (unless that old island still runs), its start-up entry, Apps & features entry and
    // folder at the end (see migrate.rs).
    if args.iter().any(|a| a.eq_ignore_ascii_case("--install")) {
        if !migrate::legacy_island_running() {
            migrate::data();
        }
        let has = |f: &str| args.iter().any(|a| a.eq_ignore_ascii_case(f));
        let desktop = has("--desktop") || (!has("--no-desktop") && installer::has_desktop_shortcut());
        let startup = !args.iter().any(|a| a.eq_ignore_ascii_case("--no-startup"));
        match installer::install(desktop) {
            Ok(()) => {
                if startup {
                    store::set_startup(true, Some(&installer::installed_exe()));
                }
                app_info::log_write(&format!(
                    "installed to {} (startup: {})",
                    installer::install_dir().display(),
                    startup
                ));
                std::process::exit(0);
            }
            Err(e) => {
                app_info::log_write(&format!("install failed: {}", e));
                std::process::exit(1);
            }
        }
    }

    // 1c. `--ext new|list|path`: extensions from a terminal (extensions/cli.rs)
    if let Some(pos) = args.iter().position(|a| a.eq_ignore_ascii_case("--ext")) {
        std::process::exit(extensions::cli::run(&args[pos + 1..]));
    }

    // 2. `--ipc <cmd> [args...]`
    if let Some(pos) = args.iter().position(|a| a.eq_ignore_ascii_case("--ipc")) {
        let payload: Vec<String> = args[pos + 1..].to_vec();
        if payload.is_empty() {
            std::process::exit(1);
        }
        let ok = ipc::send(&payload);
        std::process::exit(if ok { 0 } else { 1 });
    }

    // too old a Windows: say so, rather than fail on the Qt runtime with a misleading message
    if !compat::supported_or_explain() {
        std::process::exit(1);
    }

    let is_restart = args.iter().any(|a| a.eq_ignore_ascii_case("--restart"));
    let silent = args.iter().any(|a| a.eq_ignore_ascii_case("--silent"));
    if is_restart {
        thread::sleep(Duration::from_millis(800));
    }

    // 3. One island at a time: `FluxIsland_SingleInstance`, and the mutex islands from before the
    // rename hold (an old one that's running is asked to quit). Only then is the old data folder
    // moved, with nothing left writing to it.
    let mutex_handle = unsafe {
        let h = CreateMutexW(None, true, w!("FluxIsland_SingleInstance")).unwrap_or_default();
        if GetLastError() == ERROR_ALREADY_EXISTS {
            let _ = ipc::send(&["expand".to_string()]);
            if !h.0.is_null() {
                let _ = CloseHandle(h);
            }
            return;
        }
        h
    };
    let Some(legacy_mutex) = migrate::take_legacy_mutex() else {
        unsafe {
            let _ = CloseHandle(mutex_handle);
        }
        return;
    };
    migrate::data();
    migrate::carry_over_startup();

    unsafe {
        let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
    }

    app_info::startup_mark("main");
    let store = Store::load();
    app_info::startup_mark("settings loaded");
    let renderer_mode = store.s.renderer;
    let mut ctrl = AppController::new(store, silent);
    app_info::startup_mark("controller built");

    let code = qt::run_qt_app(&mut ctrl, renderer_mode);
    // where the song was, for a restart in the middle of it
    ctrl.save_media_resume();

    for h in [mutex_handle, legacy_mutex] {
        if !h.0.is_null() {
            unsafe {
                let _ = CloseHandle(h);
            }
        }
    }
    // An update was just swapped in: this process (its windows closed, the single-instance mutex
    // let go) starts the new build and stays until it's up, to put this one back if it isn't.
    if ctrl.restarting_for_update() {
        updater::relaunch_and_watch(Duration::from_secs(90));
    }
    std::process::exit(code);
}
