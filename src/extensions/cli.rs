//! `FluxIsland.exe --ext …` from a terminal:
//!
//! ```text
//! --ext new <id> [page|float|game]   a starter extension, loaded at once in a running island and
//!                                    reloaded as you save its files
//! --ext list                         what's found, and what runs
//! --ext path                         where installed extensions live
//! ```

use super::registry::{installed_root, scan};
use super::scaffold;
use std::path::PathBuf;

#[link(name = "kernel32")]
extern "system" {
    fn AttachConsole(process_id: u32) -> i32;
}

/// Prints go to the terminal this was started from (the app has no console of its own).
fn attach_terminal() {
    unsafe {
        AttachConsole(u32::MAX); // ATTACH_PARENT_PROCESS
    }
}

/// Runs `--ext <args>`; the exit code.
pub fn run(args: &[String]) -> i32 {
    attach_terminal();
    let sub = args.first().map(|s| s.to_ascii_lowercase()).unwrap_or_default();
    match sub.as_str() {
        "new" => {
            let Some(id) = args.get(1) else {
                println!("usage: --ext new <id> [{}]", scaffold::kinds().join("|"));
                return 1;
            };
            let kind = args.get(2).map(String::as_str).unwrap_or("page");
            match scaffold::create(&installed_root(), id, kind) {
                Ok(dir) => {
                    println!("Made {}", dir.display());
                    // a running island loads it as one being developed (reloaded on every save)
                    let parts = vec!["ext".to_string(), "dev".to_string(), dir.to_string_lossy().into_owned()];
                    if crate::ipc::send(&parts) {
                        println!("It's on: edit its files and save to see the change.");
                    } else {
                        println!("Start {} and turn it on in Settings → Extensions.", env!("FLUX_APP_NAME"));
                    }
                    0
                }
                Err(e) => {
                    println!("{}", e);
                    1
                }
            }
        }
        "list" => {
            let s = crate::store::Store::load().s;
            let dev: Vec<PathBuf> = s.ext_dev.iter().map(PathBuf::from).collect();
            let found = scan(&installed_root(), &dev);
            if found.is_empty() {
                println!("No extensions in {}", installed_root().display());
            }
            for e in &found {
                let state = if !e.ok() {
                    "can't load"
                } else if s.ext_load.iter().any(|x| x == e.id()) {
                    "on"
                } else {
                    "off"
                };
                println!(
                    "{:<20} {:<10} {}{}  {}",
                    e.id(),
                    state,
                    e.manifest.contributes(),
                    if e.dev { "  (development)" } else { "" },
                    e.dir.display()
                );
                for p in &e.problems {
                    println!("    {}", p);
                }
            }
            0
        }
        "path" => {
            println!("{}", installed_root().display());
            0
        }
        _ => {
            println!("--ext new <id> [{}] | list | path", scaffold::kinds().join("|"));
            1
        }
    }
}
