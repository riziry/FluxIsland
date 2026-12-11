//! `FluxIsland.exe --ext …` from a terminal:
//!
//! ```text
//! --ext new <id> [page|float|game|helper|template]
//!                                    a starter extension, loaded at once in a running island and
//!                                    reloaded as you save its files (template: the full one, with
//!                                    a README and a GitHub release workflow)
//! --ext sdk [folder]                 the Flux SDK's files for your editor's QML language server;
//!                                    with an extension's folder, its .qmlls.ini too
//! --ext install owner/repo[@branch][/folder]   from GitHub (off until you turn it on)
//! --ext update [id]                  newer versions of those installed from GitHub
//! --ext remove <id>                  an installed one (what it kept stays)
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

/// A running island looks again (and reads an updated extension's files again).
fn tell_island(id: &str) {
    let _ = crate::ipc::send(&["ext".to_string(), "reload".to_string(), id.to_string()]);
}

/// Runs `--ext <args>`; the exit code.
pub fn run(args: &[String]) -> i32 {
    attach_terminal();
    let sub = args.first().map(|s| s.to_ascii_lowercase()).unwrap_or_default();
    // the switches in the config file / Settings → Extensions
    let s = crate::store::Store::load().s;
    if !s.ext_enabled && matches!(sub.as_str(), "new" | "install" | "update" | "list") {
        println!("Extensions are off: turn them on in Settings → Extensions, or `extensions {{ enabled = true }}` in the config file.");
        if sub != "list" {
            return 1;
        }
    }
    if !s.ext_github && matches!(sub.as_str(), "install" | "update") {
        println!("Installs from GitHub are off: Settings → Extensions, or `extensions {{ github = true }}` in the config file.");
        return 1;
    }
    match sub.as_str() {
        "new" => {
            let Some(id) = args.get(1) else {
                println!("usage: --ext new <id> [{}]", scaffold::kinds().join("|"));
                for (k, what) in scaffold::described() {
                    println!("  {:<9} {}", k, what);
                }
                return 1;
            };
            let kind = args.get(2).map(String::as_str).unwrap_or("page");
            match scaffold::create(&installed_root(), id, kind) {
                Ok(dir) => {
                    println!("Made {}", dir.display());
                    // editors: .qmlls.ini pointing at the Flux SDK's files
                    if let Err(e) = super::sdk::set_up_folder(&dir) {
                        println!("(no editor support: {})", e);
                    }
                    // a running island loads it as one being developed (reloaded on every save)
                    let parts = vec!["ext".to_string(), "dev".to_string(), dir.to_string_lossy().into_owned()];
                    if crate::ipc::send(&parts) {
                        println!("It's on: edit its files and save to see the change.");
                    } else {
                        // no island running: turned on (as one being written) in the settings and
                        // the config file, for the next start
                        let mut store = crate::store::Store::load();
                        let path = dir.to_string_lossy().into_owned();
                        if !store.s.ext_dev.iter().any(|d| d.eq_ignore_ascii_case(&path)) {
                            store.s.ext_dev.push(path);
                        }
                        if !store.s.ext_load.iter().any(|x| x == id) {
                            store.s.ext_load.push(id.to_string());
                        }
                        store.save_settings();
                        println!(
                            "It's on for when {} starts: then edit its files and save to see the change.",
                            env!("FLUX_APP_NAME")
                        );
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
                } else if !s.ext_enabled {
                    // (extensions:enabled = false: none runs, whatever its own switch says)
                    "off"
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
                if let Some(src) = &e.source {
                    println!("    from {} ({})", src.describe(), if src.version.is_empty() { &src.from } else { &src.version });
                }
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
        // the Flux SDK's files for an editor; with a folder, its .qmlls.ini too
        "sdk" => {
            let res = match args.get(1) {
                Some(folder) => {
                    let dir = PathBuf::from(folder);
                    let dir = dir.canonicalize().map(|d| PathBuf::from(d.to_string_lossy().trim_start_matches(r"\\?\"))).unwrap_or(dir);
                    super::sdk::set_up_folder(&dir).map(|import| {
                        println!("Wrote {}", dir.join(".qmlls.ini").display());
                        import
                    })
                }
                None => super::sdk::write(&super::sdk::default_dir(), true),
            };
            match res {
                Ok(import) => {
                    println!("The Flux SDK for your editor: {}", super::sdk::default_dir().display());
                    println!("Import path: {}", import.display());
                    println!("(qmlls reads it from a .qmlls.ini in your extension's folder: --ext sdk <folder> writes one)");
                    0
                }
                Err(e) => {
                    println!("{}", e);
                    1
                }
            }
        }
        "install" => {
            let Some(target) = args.get(1) else {
                println!("usage: --ext install owner/repo[@branch][/folder]");
                return 1;
            };
            println!("Getting {} from GitHub…", target);
            match super::install::install(&installed_root(), target) {
                Ok((id, version, updated)) => {
                    println!("{} {} {}", if updated { "Updated" } else { "Installed" }, id, version);
                    if !updated {
                        println!("It's off: turn it on in Settings → Extensions (it runs as part of the island: only ones you trust).");
                    }
                    tell_island(&id);
                    0
                }
                Err(e) => {
                    println!("{}", e);
                    1
                }
            }
        }
        "update" => {
            let only = args.get(1).cloned();
            let found = scan(&installed_root(), &[]);
            let mut code = 0;
            let mut any = false;
            for e in found.iter().filter(|e| only.as_deref().map_or(true, |o| o == e.id())) {
                let Some(src) = &e.source else { continue };
                any = true;
                match super::install::update_available(src) {
                    Ok(Some(v)) => {
                        let mut t = src.repo.clone();
                        if !src.branch.is_empty() {
                            t = format!("{}@{}", t, src.branch);
                        }
                        if !src.path.is_empty() {
                            t = format!("{}/{}", t, src.path);
                        }
                        match super::install::install(&installed_root(), &t) {
                            Ok(_) => {
                                println!("{}: updated to {}", e.id(), v);
                                tell_island(e.id());
                            }
                            Err(err) => {
                                println!("{}: {}", e.id(), err);
                                code = 1;
                            }
                        }
                    }
                    Ok(None) => println!("{}: up to date", e.id()),
                    Err(err) => {
                        println!("{}: {}", e.id(), err);
                        code = 1;
                    }
                }
            }
            if !any {
                println!("Nothing here came from GitHub{}", only.map(|o| format!(" called {}", o)).unwrap_or_default());
            }
            code
        }
        "remove" => {
            let Some(id) = args.get(1) else {
                println!("usage: --ext remove <id>");
                return 1;
            };
            // a running island turns it off and closes its helper first
            if crate::ipc::send(&["ext".to_string(), "remove".to_string(), id.clone()]) {
                println!("Removed {} (what it kept stays)", id);
                return 0;
            }
            match scan(&installed_root(), &[]).into_iter().find(|e| e.id() == id && !e.dev) {
                Some(e) => match super::install::remove(&e.dir) {
                    Ok(()) => {
                        println!("Removed {} (what it kept stays)", id);
                        0
                    }
                    Err(err) => {
                        println!("{}", err);
                        1
                    }
                },
                None => {
                    println!("No installed extension called {}", id);
                    1
                }
            }
        }
        _ => {
            println!(
                "--ext new <id> [{}] | sdk [folder] | install owner/repo[@branch][/folder] | update [id] | remove <id> | list | path",
                scaffold::kinds().join("|")
            );
            1
        }
    }
}
