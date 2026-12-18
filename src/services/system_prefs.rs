//! What Windows asks of apps that the island follows: its own Do not disturb, the "Animation
//! effects" switch (Accessibility → Visual effects) and energy saver.
//!
//! - **Do not disturb** (Focus assist on Windows 10) is the shell's quiet-hours profile, a WNF state
//!   (`WNF_SHEL_QUIETHOURS_ACTIVE_PROFILE_CHANGED`: 0 off, 1 priority only, 2 alarms only). Windows
//!   doesn't document it, so the two ntdll functions are looked up at run time: on a Windows without
//!   them nothing is watched and the island's own switch is all there is. It's a subscription, not a
//!   poll: ntdll calls back on its thread pool when the profile changes.
//! - **Animation effects**: `SPI_GETCLIENTAREAANIMATION`, read again when Windows broadcasts a
//!   setting change (`win_msg.rs`, `WM_SETTINGCHANGE`).
//! - **Energy saver** (battery saver on Windows 10): `GetSystemPowerStatus`'s status flag, read on
//!   each power broadcast (`win_msg.rs` registers for the saver's own notifications too).

use crate::services::{AppEvent, EventSink};
use std::ffi::c_void;
use std::sync::Mutex;
use windows::core::{s, w};
use windows::Win32::System::LibraryLoader::{GetModuleHandleW, GetProcAddress};
use windows::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows::Win32::UI::WindowsAndMessaging::{
    SystemParametersInfoW, SPI_GETCLIENTAREAANIMATION, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS,
};

/// The shell's quiet-hours profile (Do not disturb / Focus assist).
const WNF_SHEL_QUIETHOURS_ACTIVE_PROFILE_CHANGED: u64 = 0x0D83_063E_A3BF_1C75;

type NtQueryWnfStateData = unsafe extern "system" fn(
    state_name: *const u64,
    type_id: *const c_void,
    explicit_scope: *const c_void,
    change_stamp: *mut u32,
    buffer: *mut c_void,
    buffer_size: *mut u32,
) -> i32;
type WnfCallback = unsafe extern "system" fn(
    state_name: u64,
    change_stamp: u32,
    type_id: *const c_void,
    context: *mut c_void,
    buffer: *const c_void,
    buffer_size: u32,
) -> i32;
type RtlSubscribeWnfStateChangeNotification = unsafe extern "system" fn(
    subscription: *mut *mut c_void,
    state_name: u64,
    change_stamp: u32,
    callback: WnfCallback,
    context: *mut c_void,
    type_id: *const c_void,
    serialization_group: u32,
    unknown: u32,
) -> i32;
type RtlUnsubscribeWnfStateChangeNotification = unsafe extern "system" fn(subscription: *mut c_void) -> i32;

static DND_SINK: Mutex<Option<EventSink>> = Mutex::new(None);

/// A quiet-hours profile as Do not disturb: anything but "off".
fn profile_is_quiet(buf: *const c_void, size: u32) -> bool {
    if buf.is_null() || size < 4 {
        return false;
    }
    unsafe { std::ptr::read_unaligned(buf as *const u32) != 0 }
}

unsafe extern "system" fn on_quiet_hours(
    _state_name: u64,
    _change_stamp: u32,
    _type_id: *const c_void,
    _context: *mut c_void,
    buffer: *const c_void,
    buffer_size: u32,
) -> i32 {
    let on = profile_is_quiet(buffer, buffer_size);
    if let Ok(g) = DND_SINK.lock() {
        if let Some(sink) = g.as_ref() {
            sink.send(AppEvent::WindowsDnd(on));
        }
    }
    0
}

/// Watches Windows' Do not disturb while it lives.
pub struct WindowsDndWatcher {
    subscription: *mut c_void,
    unsubscribe: Option<RtlUnsubscribeWnfStateChangeNotification>,
    /// Do not disturb was on when the watch started
    pub initially_on: bool,
}

// (the subscription is a handle ntdll owns; it's only passed back to ntdll)
unsafe impl Send for WindowsDndWatcher {}

impl WindowsDndWatcher {
    /// Reads the state now and subscribes to its changes. None where Windows doesn't have it.
    pub fn start(sink: EventSink) -> Option<Self> {
        unsafe {
            let ntdll = GetModuleHandleW(w!("ntdll.dll")).ok()?;
            let query: NtQueryWnfStateData = std::mem::transmute(GetProcAddress(ntdll, s!("NtQueryWnfStateData"))?);
            let subscribe: RtlSubscribeWnfStateChangeNotification =
                std::mem::transmute(GetProcAddress(ntdll, s!("RtlSubscribeWnfStateChangeNotification"))?);
            let unsubscribe: Option<RtlUnsubscribeWnfStateChangeNotification> =
                GetProcAddress(ntdll, s!("RtlUnsubscribeWnfStateChangeNotification")).map(|f| std::mem::transmute(f));

            let name = WNF_SHEL_QUIETHOURS_ACTIVE_PROFILE_CHANGED;
            let mut stamp = 0u32;
            let mut buf = [0u8; 16];
            let mut size = buf.len() as u32;
            let status = query(&name, std::ptr::null(), std::ptr::null(), &mut stamp, buf.as_mut_ptr() as *mut c_void, &mut size);
            if status < 0 {
                crate::app_info::log_trace(&format!("windows dnd: can't read it (0x{:08X})", status as u32));
                return None;
            }
            let initially_on = profile_is_quiet(buf.as_ptr() as *const c_void, size);

            *DND_SINK.lock().unwrap() = Some(sink);
            let mut subscription: *mut c_void = std::ptr::null_mut();
            // from the stamp just read: only changes after it call back
            let status = subscribe(&mut subscription, name, stamp, on_quiet_hours, std::ptr::null_mut(), std::ptr::null(), 0, 0);
            if status < 0 || subscription.is_null() {
                crate::app_info::log_trace(&format!("windows dnd: can't watch it (0x{:08X})", status as u32));
                *DND_SINK.lock().unwrap() = None;
                return None;
            }
            Some(Self { subscription, unsubscribe, initially_on })
        }
    }
}

impl Drop for WindowsDndWatcher {
    fn drop(&mut self) {
        if let Some(unsub) = self.unsubscribe {
            if !self.subscription.is_null() {
                unsafe {
                    unsub(self.subscription);
                }
            }
        }
        if let Ok(mut g) = DND_SINK.lock() {
            *g = None;
        }
    }
}

/// Windows' "Animation effects" switch (Settings → Accessibility → Visual effects). True when it
/// can't be read.
pub fn windows_animations_on() -> bool {
    let mut on = windows::Win32::Foundation::BOOL(1);
    let ok = unsafe {
        SystemParametersInfoW(
            SPI_GETCLIENTAREAANIMATION,
            0,
            Some(&mut on as *mut _ as *mut c_void),
            SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0),
        )
    };
    ok.is_err() || on.as_bool()
}

/// Energy saver (battery saver on Windows 10) is on.
pub fn energy_saver_on() -> bool {
    let mut sps = SYSTEM_POWER_STATUS::default();
    unsafe { GetSystemPowerStatus(&mut sps).is_ok() && sps.SystemStatusFlag == 1 }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_quiet_profile_is_anything_but_off() {
        let off = 0u32.to_le_bytes();
        let priority = 1u32.to_le_bytes();
        let alarms = 2u32.to_le_bytes();
        assert!(!profile_is_quiet(off.as_ptr() as *const c_void, 4));
        assert!(profile_is_quiet(priority.as_ptr() as *const c_void, 4));
        assert!(profile_is_quiet(alarms.as_ptr() as *const c_void, 4));
        assert!(!profile_is_quiet(priority.as_ptr() as *const c_void, 2), "too short: not trusted");
        assert!(!profile_is_quiet(std::ptr::null(), 4));
    }

    /// Live: what Windows says right now (cargo test --bin FluxIsland live_system_prefs -- --ignored --nocapture).
    #[test]
    #[ignore]
    fn live_system_prefs() {
        let (tx, _rx) = std::sync::mpsc::channel();
        let sink = EventSink::new(tx);
        let w = WindowsDndWatcher::start(sink);
        println!("windows dnd watch: {}", if w.is_some() { "ok" } else { "unavailable" });
        if let Some(w) = &w {
            println!("do not disturb on: {}", w.initially_on);
        }
        println!("animation effects on: {}", windows_animations_on());
        println!("energy saver on: {}", energy_saver_on());
    }
}
