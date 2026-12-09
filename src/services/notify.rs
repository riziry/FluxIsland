// Windows UserNotificationListener toast reader, app icons, click-to-focus/launch, & Do Not Disturb.
use crate::gfx::{shell_icon, shell_thumb, BgraImage};
use crate::services::{AppEvent, EventSink};
use std::collections::{HashMap, HashSet};
use std::env;
use std::path::Path;
use std::process::Command;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;
use windows::core::PCWSTR;
use windows::UI::Notifications::Management::{
    UserNotificationListener, UserNotificationListenerAccessStatus,
};
use windows::UI::Notifications::{KnownNotificationBindings, NotificationKinds, UserNotification};
use windows::Win32::Foundation::{BOOL, HWND, LPARAM};
use windows::Win32::System::Threading::{
    OpenProcess, QueryFullProcessImageNameW, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, GetWindowTextLengthW, GetWindowThreadProcessId, IsIconic, IsWindowVisible,
    SetForegroundWindow, ShowWindow, SW_RESTORE,
};

/// Whether anything wants app notifications read (their notes on the island, or the
/// Notifications page's history). Off, the listener's thread sleeps (parked, no polling) until
/// it's wanted again (`set_listening`).
static LISTENING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);
static LISTENER: std::sync::OnceLock<thread::Thread> = std::sync::OnceLock::new();

/// Wakes the listener when it's wanted again; puts it to sleep (at its next look) when not.
pub fn set_listening(on: bool) {
    let was = LISTENING.swap(on, std::sync::atomic::Ordering::SeqCst);
    if on && !was {
        if let Some(t) = LISTENER.get() {
            t.unpark();
        }
    }
}

pub struct NotifyService {
    recent_apps: Arc<Mutex<Vec<String>>>,
}

impl NotifyService {
    pub fn new(sink: EventSink) -> Self {
        let recent_apps = Arc::new(Mutex::new(Vec::new()));
        let recent_c = recent_apps.clone();

        thread::spawn(move || {
            unsafe {
                let _ = windows::Win32::System::Com::CoInitializeEx(
                    None,
                    windows::Win32::System::Com::COINIT_MULTITHREADED,
                );
            }
            let Ok(nl) = UserNotificationListener::Current() else {
                sink.send(AppEvent::NotifyStatus("not available".to_string()));
                return;
            };
            let mut status = nl
                .GetAccessStatus()
                .unwrap_or(UserNotificationListenerAccessStatus::Unspecified);
            if status != UserNotificationListenerAccessStatus::Allowed {
                if let Ok(op) = nl.RequestAccessAsync() {
                    if let Ok(st) = op.get() {
                        status = st;
                    }
                }
            }
            let status_str = match status {
                UserNotificationListenerAccessStatus::Allowed => "active",
                UserNotificationListenerAccessStatus::Denied => "denied",
                UserNotificationListenerAccessStatus::Unspecified => "not allowed yet",
                _ => "not available",
            };
            sink.send(AppEvent::NotifyStatus(status_str.to_string()));
            if status != UserNotificationListenerAccessStatus::Allowed {
                return;
            }

            // Every notification already looked at, with its app's name. Asking a notification for
            // its app goes out to other processes (~1.5 ms each), so it's done once per
            // notification, not on every poll for all of them (the Action Center keeps dozens).
            let mut seen: HashMap<u32, String> = HashMap::new();
            let mut icon_cache: HashMap<String, Option<BgraImage>> = HashMap::new();

            // Suppress existing notification history at startup
            if let Ok(list) = nl
                .GetNotificationsAsync(NotificationKinds::Toast)
                .and_then(|o| o.get())
            {
                let mut apps = Vec::new();
                for n in list {
                    let Ok(id) = n.Id() else { continue };
                    let (app, _) = app_of(&n);
                    if !app.is_empty() && !apps.contains(&app) {
                        apps.push(app.clone());
                    }
                    seen.insert(id, app);
                }
                *recent_c.lock().unwrap() = apps;
            }

            let _ = LISTENER.set(thread::current());
            let mut polled_at = std::time::Instant::now();
            loop {
                thread::sleep(NOTIFY_POLL);
                // nothing wants them (notes off and no history): sleep until something does, then
                // take what arrived meanwhile as already seen (no burst of old notes)
                if !LISTENING.load(std::sync::atomic::Ordering::SeqCst) {
                    while !LISTENING.load(std::sync::atomic::Ordering::SeqCst) {
                        thread::park();
                    }
                    if let Ok(list) = nl.GetNotificationsAsync(NotificationKinds::Toast).and_then(|o| o.get()) {
                        for n in list {
                            if let Ok(id) = n.Id() {
                                seen.entry(id).or_insert_with(|| app_of(&n).0);
                            }
                        }
                    }
                    continue;
                }
                // nobody can see the island: look less often (what arrives is still shown and kept),
                // and again within a tick once the screen is back
                if crate::services::nobody_watching() && polled_at.elapsed() < NOTIFY_POLL_AWAY {
                    continue;
                }
                polled_at = std::time::Instant::now();
                let Ok(list) = nl
                    .GetNotificationsAsync(NotificationKinds::Toast)
                    .and_then(|o| o.get())
                else {
                    continue;
                };

                let mut now_ids: HashSet<u32> = HashSet::new();
                let mut apps_distinct: Vec<String> = Vec::new();
                // WinRT DateTime UniversalTime is 100ns ticks since 1601-01-01 UTC
                let now_1601_ticks = current_filetime_ticks();

                for n in list {
                    let Ok(id) = n.Id() else { continue };
                    now_ids.insert(id);

                    if let Some(app) = seen.get(&id) {
                        if !app.is_empty() && !apps_distinct.contains(app) {
                            apps_distinct.push(app.clone());
                        }
                        continue;
                    }
                    let (app, aumid) = app_of(&n);
                    if !app.is_empty() && !apps_distinct.contains(&app) {
                        apps_distinct.push(app.clone());
                    }
                    seen.insert(id, app.clone());

                    // Stale check (> 90 seconds old)
                    if let Ok(ct) = n.CreationTime() {
                        let age_secs = (now_1601_ticks - ct.UniversalTime) as f64 / 10_000_000.0;
                        if age_secs > 90.0 {
                            continue;
                        }
                    }

                    // Extract ToastGeneric text elements
                    let mut texts: Vec<String> = Vec::new();
                    if let Ok(notif) = n.Notification() {
                        if let Ok(vis) = notif.Visual() {
                            if let Ok(generic_name) = KnownNotificationBindings::ToastGeneric() {
                                if let Ok(binding) = vis.GetBinding(&generic_name) {
                                    if let Ok(els) = binding.GetTextElements() {
                                        for el in els {
                                            if let Ok(t) = el.Text() {
                                                let s = t.to_string().trim().to_string();
                                                if !s.is_empty() {
                                                    texts.push(s);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    let title = texts.first().cloned().unwrap_or_else(|| {
                        if !app.is_empty() {
                            app.clone()
                        } else {
                            "Notification".to_string()
                        }
                    });
                    let mut body = if texts.len() > 1 {
                        texts[1..]
                            .join(" · ")
                            .replace('\r', " ")
                            .replace('\n', " ")
                    } else {
                        String::new()
                    };
                    if body.chars().count() > 220 {
                        body = body.chars().take(220).collect::<String>() + "…";
                    }

                    let icon = if !aumid.is_empty() {
                        icon_cache
                            .entry(aumid.clone())
                            .or_insert_with(|| resolve_app_icon(&aumid))
                            .clone()
                    } else {
                        None
                    };

                    sink.send(AppEvent::AppNotification {
                        app,
                        aumid,
                        title,
                        body,
                        icon,
                    });
                }

                seen.retain(|id, _| now_ids.contains(id));
                if !apps_distinct.is_empty() {
                    *recent_c.lock().unwrap() = apps_distinct;
                }
            }
        });

        Self { recent_apps }
    }

    pub fn recent_apps(&self) -> Vec<String> {
        self.recent_apps.lock().unwrap().clone()
    }
}

/// A notification's app: (display name, AUMID); empty where Windows doesn't say.
fn app_of(n: &UserNotification) -> (String, String) {
    let mut app = String::new();
    let mut aumid = String::new();
    if let Ok(ai) = n.AppInfo() {
        if let Ok(au) = ai.AppUserModelId() {
            aumid = au.to_string();
        }
        if let Ok(di) = ai.DisplayInfo() {
            if let Ok(dn) = di.DisplayName() {
                app = dn.to_string();
            }
        }
    }
    (app, aumid)
}

/// Windows has no working "notification arrived" event for desktop apps (Microsoft documents the
/// listener's event as broken), so the list is polled: every 1.5 s, also while you watch a video
/// without touching anything; about every 4.5 s while nobody can see the screen (locked, or the
/// display off), and again within 1.5 s once it's back.
const NOTIFY_POLL: Duration = Duration::from_millis(1500);
const NOTIFY_POLL_AWAY: Duration = Duration::from_millis(4500);

fn current_filetime_ticks() -> i64 {
    // 1601-01-01 to 1970-01-01 is 11644473600 seconds
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default();
    (now.as_secs() as i64 + 11_644_473_600) * 10_000_000 + (now.subsec_nanos() as i64 / 100)
}

fn resolve_app_icon(aumid: &str) -> Option<BgraImage> {
    let primary = format!("shell:AppsFolder\\{}", aumid);
    if let Some(img) = shell_thumb(&primary, 64).or_else(|| shell_icon(&primary)) {
        return Some(img);
    }
    if let Some(dash) = aumid.rfind('-') {
        let suffix = &aumid[dash + 1..];
        if !suffix.is_empty() {
            let alt = format!("shell:AppsFolder\\{}", suffix);
            return shell_thumb(&alt, 64).or_else(|| shell_icon(&alt));
        }
    }
    None
}

/// Focuses a running window matching `aumid` or `app_name`, or launches via `AppsFolder` / path.
pub fn open_notification_app(
    aumid: &str,
    app_name: &str,
    known_aumids: &HashMap<String, String>,
    self_pid: u32,
) {
    if focus_running_app(aumid, app_name, self_pid) {
        return;
    }
    let mut candidates = vec![aumid.to_string()];
    if let Some(dash) = aumid.rfind('-') {
        candidates.push(aumid[dash + 1..].to_string());
    }
    for id in &candidates {
        if !id.is_empty() && known_aumids.contains_key(&id.to_ascii_lowercase()) {
            let _ = Command::new("explorer.exe")
                .arg(format!("shell:AppsFolder\\{}", id))
                .spawn();
            return;
        }
    }
    if let Some(exe_path) = expand_aumid_path(aumid) {
        if Path::new(&exe_path).is_file() {
            let _ = Command::new(&exe_path).spawn();
        }
    }
}

fn expand_aumid_path(aumid: &str) -> Option<String> {
    let replacements = [
        ("{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}", "SystemRoot", Some("System32")),
        ("{F38BF404-1D43-42F2-9305-67DE0B28FC23}", "SystemRoot", None),
        ("{6D809377-6AF0-444B-8957-A3773F02200E}", "ProgramFiles", None),
        ("{7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}", "ProgramFiles(x86)", None),
    ];
    for (guid, env_key, sub) in replacements {
        if aumid.len() >= guid.len() && aumid[..guid.len()].eq_ignore_ascii_case(guid) {
            if let Some(base) = env::var_os(env_key) {
                let mut p = std::path::PathBuf::from(base);
                if let Some(s) = sub {
                    p = p.join(s);
                }
                let rest = aumid[guid.len()..].trim_start_matches('\\');
                return Some(p.join(rest).to_string_lossy().into_owned());
            }
        }
    }
    if Path::new(aumid).is_file() {
        Some(aumid.to_string())
    } else {
        None
    }
}

struct FocusCtx {
    target_path: Option<String>,
    app_low: String,
    app_nospace: String,
    self_pid: u32,
    found: Option<HWND>,
}

fn focus_running_app(aumid: &str, app_name: &str, self_pid: u32) -> bool {
    let mut ctx = FocusCtx {
        target_path: expand_aumid_path(aumid).map(|s| s.to_ascii_lowercase()),
        app_low: app_name.trim().to_ascii_lowercase(),
        app_nospace: app_name.trim().to_ascii_lowercase().replace(' ', ""),
        self_pid,
        found: None,
    };

    unsafe extern "system" fn enum_cb(hwnd: HWND, lparam: LPARAM) -> BOOL {
        let ctx = &mut *(lparam.0 as *mut FocusCtx);
        if !IsWindowVisible(hwnd).as_bool() || GetWindowTextLengthW(hwnd) <= 0 {
            return BOOL(1);
        }
        let mut pid = 0u32;
        GetWindowThreadProcessId(hwnd, Some(&mut pid));
        if pid == 0 || pid == ctx.self_pid {
            return BOOL(1);
        }
        if let Ok(hproc) = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid) {
            let mut buf = [0u16; 520];
            let mut len = buf.len() as u32;
            if QueryFullProcessImageNameW(
                hproc,
                PROCESS_NAME_WIN32,
                windows::core::PWSTR(buf.as_mut_ptr()),
                &mut len,
            )
            .is_ok()
            {
                let full = String::from_utf16_lossy(&buf[..len as usize]).to_ascii_lowercase();
                let stem = Path::new(&full)
                    .file_stem()
                    .and_then(|s| s.to_str())
                    .unwrap_or("")
                    .to_ascii_lowercase();
                let path_hit = ctx
                    .target_path
                    .as_ref()
                    .map(|tp| tp == &full)
                    .unwrap_or(false);
                let name_hit = stem.len() >= 3
                    && !ctx.app_low.is_empty()
                    && (ctx.app_low.contains(&stem) || stem.contains(&ctx.app_nospace));
                if path_hit || name_hit {
                    ctx.found = Some(hwnd);
                    let _ = windows::Win32::Foundation::CloseHandle(hproc);
                    return BOOL(0);
                }
            }
            let _ = windows::Win32::Foundation::CloseHandle(hproc);
        }
        BOOL(1)
    }

    unsafe {
        let _ = EnumWindows(Some(enum_cb), LPARAM(&mut ctx as *mut FocusCtx as isize));
        if let Some(hwnd) = ctx.found {
            if IsIconic(hwnd).as_bool() {
                let _ = ShowWindow(hwnd, SW_RESTORE);
            }
            let _ = SetForegroundWindow(hwnd);
            let _ = PCWSTR::null();
            return true;
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;
    use windows::Win32::Foundation::FILETIME;
    use windows::Win32::System::Threading::{GetCurrentProcess, GetProcessTimes};

    fn process_cpu_ms() -> f64 {
        let (mut a, mut b, mut k, mut u) = (FILETIME::default(), FILETIME::default(), FILETIME::default(), FILETIME::default());
        unsafe {
            let _ = GetProcessTimes(GetCurrentProcess(), &mut a, &mut b, &mut k, &mut u);
        }
        let t = |f: FILETIME| ((f.dwHighDateTime as u64) << 32 | f.dwLowDateTime as u64) as f64 / 10_000.0;
        t(k) + t(u)
    }

    // What one poll of the notification list costs, the way it was (every notification's app
    // looked up each time) and the way it is (ids only, apps for new ones):
    // `cargo test live_notify_poll_cost -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn live_notify_poll_cost() {
        unsafe {
            let _ = windows::Win32::System::Com::CoInitializeEx(None, windows::Win32::System::Com::COINIT_MULTITHREADED);
        }
        let nl = UserNotificationListener::Current().expect("listener");
        println!("access: {:?}", nl.GetAccessStatus().map(|s| s.0));
        let poll = |apps: bool| -> usize {
            let list = nl.GetNotificationsAsync(NotificationKinds::Toast).and_then(|o| o.get()).expect("list");
            let mut n = 0;
            for x in list {
                let _ = x.Id();
                if apps {
                    let _ = app_of(&x);
                }
                n += 1;
            }
            n
        };
        poll(true); // warm up
        for (label, apps) in [("before: every app looked up", true), ("now: ids only", false)] {
            let (cpu0, t0) = (process_cpu_ms(), Instant::now());
            let mut count = 0;
            for _ in 0..20 {
                count = poll(apps);
            }
            println!(
                "{:<28} {} notifications · {:5.1} ms per poll · {:5.1} ms CPU per poll",
                label,
                count,
                t0.elapsed().as_secs_f64() * 1000.0 / 20.0,
                (process_cpu_ms() - cpu0) / 20.0
            );
        }
    }

    // Sends a real notification through Windows ("Flux Island test", from Windows PowerShell) and
    // times how long the listener takes to report it, twice, then takes them out of the Action
    // Center. Your running island sees them too (and keeps them in its history):
    // `cargo test live_notify_latency -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn live_notify_latency() {
        let ps = |script: &str| -> String {
            crate::proc::output_with_timeout(
                Command::new("powershell.exe").args(["-NoProfile", "-NonInteractive", "-Command", script]),
                Duration::from_secs(20),
            )
            .map(|o| o.stdout_text())
            .unwrap_or_default()
        };
        const AUMID: &str = r"{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe";
        let types = "[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null; [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null;";
        let (tx, rx) = std::sync::mpsc::channel();
        let _svc = NotifyService::new(EventSink::new(tx));
        let unix_ms = || std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as i64;
        let t0 = Instant::now();
        loop {
            match rx.recv_timeout(Duration::from_secs(10)) {
                Ok(AppEvent::NotifyStatus(s)) => {
                    println!("listener: {}", s);
                    if s != "active" { return; }
                    break;
                }
                Ok(_) => {}
                Err(_) => { println!("no listener status in 10 s"); return; }
            }
        }
        // (the first list is history: let the service read it before sending ours)
        std::thread::sleep(Duration::from_millis(2500));
        while rx.try_recv().is_ok() {}
        for round in 0..2 {
            let nonce = format!("probe {} {}", round, t0.elapsed().as_nanos() % 1_000_000);
            let xml = format!(
                "<toast><visual><binding template='ToastGeneric'><text>Flux Island test</text><text>{nonce} (safe to dismiss)</text></binding></visual></toast>"
            );
            let script = format!(
                "{types} $x = New-Object Windows.Data.Xml.Dom.XmlDocument; $x.LoadXml(\"{xml}\"); \
                 $t = [Windows.UI.Notifications.ToastNotification]::new($x); $t.Tag = 'fluxtest{round}'; $t.Group = 'fluxtest'; \
                 $n = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{AUMID}'); \
                 $ms = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(); $n.Show($t); $ms"
            );
            let shown: i64 = ps(&script).trim().parse().unwrap_or(0);
            if shown == 0 { println!("round {}: the test notification couldn't be sent", round); continue; }
            let deadline = Instant::now() + Duration::from_secs(10);
            let mut got = None;
            while Instant::now() < deadline {
                if let Ok(AppEvent::AppNotification { title, body, .. }) = rx.recv_timeout(Duration::from_millis(100)) {
                    if body.contains(&nonce) { got = Some((unix_ms(), title)); break; }
                }
            }
            match got {
                Some((at, title)) => println!("round {}: \"{}\" reported {} ms after Windows showed it", round, title, at - shown),
                None => println!("round {}: NOT reported within 10 s", round),
            }
            std::thread::sleep(Duration::from_millis(700 + 400 * round as u64));
        }
        ps(&format!("{types} [Windows.UI.Notifications.ToastNotificationManager]::History.RemoveGroup('fluxtest', '{AUMID}')"));
        println!("test notifications removed from the Action Center");
    }
}
