//! `FluxIsland.exe --ext …` from a terminal:
//!
//! ```text
//! --ext new <id> [page|float|game|helper|template]
//!                                    a starter extension, loaded at once in a running island and
//!                                    reloaded as you save its files (template: the full one, with
//!                                    a README and a GitHub release workflow)
//! --ext sdk [folder]                 the Flux SDK's files for your editor's QML language server;
//!                                    with an extension's folder, its .qmlls.ini too
//! --ext install owner/repo[@branch][/folder] [--trust]
//!                                    from GitHub: downloaded and read, and what it can do printed;
//!                                    installed (off) only with --trust (exit code 2 without)
//! --ext import <folder> [--trust]    from a folder on your PC: copied and read, the same way
//! --ext update [id] [--trust]        newer versions of those installed from GitHub (one that can
//!                                    do more than the copy you have needs --trust)
//! --ext remove <id>                  an installed one (what it kept stays)
//! --ext list                         what's found, and what runs
//! --ext path                         where installed extensions live
//! ```

use super::install::{self, Staged};
use super::registry::{installed_root, scan};
use super::review;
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

/// Who it is and what a read of it found, as Settings shows it before an install.
fn print_review(st: &Staged) {
    let m = &st.manifest;
    let src = &st.src;
    println!();
    println!("{} {}{}", m.name, src.version, if m.author.is_empty() { String::new() } else { format!(" by {}", m.author) });
    let at = if src.commit.is_empty() { String::new() } else { format!(" at {}", src.commit.chars().take(7).collect::<String>()) };
    println!("from {}{}", src.describe(), at);
    if let Some(old) = &st.installed {
        println!("an update of the {} you have", if old.version.is_empty() { "copy" } else { &old.version });
    }
    let a = &st.access;
    println!();
    println!("What a read of its {} file{} found ({} lines of code):", a.files, if a.files == 1 { "" } else { "s" }, a.lines);
    let new = st.new_findings();
    for f in &a.items {
        let mark = match f.level.as_str() {
            review::HIGH => "!!",
            review::MEDIUM => " !",
            _ => "  ",
        };
        println!("{} {}{}", mark, f.title, if new.contains(&f.key) { "  (new)" } else { "" });
        println!("     {}", f.detail);
        if !f.at.is_empty() {
            println!("     seen in {}", f.at.join(", "));
        }
    }
    println!();
    println!("A quick read of its files, not a sandbox: code can hide what it does. It runs as part of the island.");
}

/// Prints what a read of it found; installs it only with `--trust` (or, for an update of one you
/// trusted, when it can't do more), else throws the copy away and says how (`again`: the command
/// after `--ext`). The exit code: 0 in, 1 went wrong, 2 waiting for your --trust.
fn ask_then_install(st: Staged, trust: bool, again: &str) -> i32 {
    print_review(&st);
    if !trust && st.needs_review() {
        println!();
        println!("Nothing is installed yet. If you trust it:");
        println!("    FluxIsland.exe --ext {} --trust", again);
        println!("(Settings → Extensions → Get more shows the same, and asks.)");
        install::discard(st);
        return 2;
    }
    match install::commit(&installed_root(), st, trust) {
        Ok((id, version, updated)) => {
            println!();
            println!("{} {} {}", if updated { "Updated" } else { "Installed" }, id, version);
            if !updated {
                println!("It's off: turn it on in Settings → Extensions, or FluxIsland.exe --ipc ext load {}", id);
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

/// The words after the verb that aren't switches (`--trust`).
fn words(args: &[String]) -> Vec<&String> {
    args.iter().skip(1).filter(|a| !a.starts_with("--")).collect()
}

fn trusting(args: &[String]) -> bool {
    args.iter().any(|a| a.eq_ignore_ascii_case("--trust"))
}

/// Runs `--ext <args>`; the exit code.
pub fn run(args: &[String]) -> i32 {
    attach_terminal();
    let sub = args.first().map(|s| s.to_ascii_lowercase()).unwrap_or_default();
    // the switches in the config file / Settings → Extensions
    let s = crate::store::Store::load().s;
    for k in crate::store::take_kept_aside() {
        println!("Couldn't read {}: what was in it is safe in {}", k.file, k.aside.display());
    }
    if !s.ext_enabled && matches!(sub.as_str(), "new" | "install" | "import" | "update" | "list") {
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
            let Some(target) = words(args).first().map(|s| s.to_string()) else {
                println!("usage: --ext install owner/repo[@branch][/folder] [--trust]");
                return 1;
            };
            println!("Getting {} from GitHub and reading it…", target);
            match install::fetch(&installed_root(), &target) {
                Ok(st) => ask_then_install(st, trusting(args), &format!("install {}", target)),
                Err(e) => {
                    println!("{}", e);
                    1
                }
            }
        }
        // from a folder on your PC, read and asked about the same way
        "import" => {
            let folder = words(args).iter().map(|s| s.as_str()).collect::<Vec<_>>().join(" ");
            if folder.is_empty() {
                println!("usage: --ext import <folder> [--trust]");
                return 1;
            }
            let dir = PathBuf::from(&folder);
            let dir = dir.canonicalize().map(|d| PathBuf::from(d.to_string_lossy().trim_start_matches(r"\\?\"))).unwrap_or(dir);
            println!("Reading {}…", dir.display());
            match install::import(&installed_root(), &dir) {
                Ok(st) => ask_then_install(st, trusting(args), &format!("import \"{}\"", dir.display())),
                Err(e) => {
                    println!("{}", e);
                    1
                }
            }
        }
        "update" => {
            let only = words(args).first().map(|s| s.to_string());
            let trust = trusting(args);
            let found = scan(&installed_root(), &[]);
            let mut code = 0;
            let mut any = false;
            for e in found.iter().filter(|e| only.as_deref().map_or(true, |o| o == e.id())) {
                let Some(src) = e.source.as_ref().filter(|s| s.is_github()) else { continue };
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
                        let st = match install::fetch(&installed_root(), &t) {
                            Ok(st) => st,
                            Err(err) => {
                                println!("{}: {}", e.id(), err);
                                code = 1;
                                continue;
                            }
                        };
                        // it can do more than the copy you have: shown, and only with --trust
                        if !trust && st.needs_review() {
                            print_review(&st);
                            println!("{}: {} can do more than the copy you have, so it wasn't updated. If you trust it:", e.id(), v);
                            println!("    FluxIsland.exe --ext update {} --trust", e.id());
                            install::discard(st);
                            code = code.max(2);
                            continue;
                        }
                        match install::commit(&installed_root(), st, trust) {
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
                "--ext new <id> [{}] | sdk [folder] | install owner/repo[@branch][/folder] [--trust] | import <folder> [--trust] | update [id] [--trust] | remove <id> | list | path",
                scaffold::kinds().join("|")
            );
            1
        }
    }
}
