// Hidden Win32 message host window (class `ipc::MSG_CLASS`, title `ipc::MSG_TITLE`) created on the Qt main GUI thread.
// Receives:
// - `WM_COPYDATA` (`FluxIsland.exe --ipc <cmd> [args]`)
// - `WM_HOTKEY` (Global hotkeys + `WinKeys` bounce hotkey)
// - `WM_CLIPBOARDUPDATE` (`AddClipboardFormatListener`)
// - `WM_POWERBROADCAST` (AC plug/unplug & battery status changes)
// - `WM_DISPLAYCHANGE` (Monitor topology / resolution changes)
// - the display going off / on (`PBT_POWERSETTINGCHANGE`) and the session locking (`WM_WTSSESSION_CHANGE`):
//   `services::nobody_watching`

use crate::ipc;
use crate::services::winkeys::BOUNCE_HK_ID;
use crate::services::{AppEvent, EventSink};
use std::sync::Mutex;
use windows::Win32::Foundation::{HANDLE, HWND, LPARAM, LRESULT, WPARAM};
use windows::Win32::System::DataExchange::{
    AddClipboardFormatListener, RemoveClipboardFormatListener,
};
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::System::Power::{
    RegisterPowerSettingNotification, UnregisterPowerSettingNotification, HPOWERNOTIFY, POWERBROADCAST_SETTING,
};
use windows::Win32::System::RemoteDesktop::{
    WTSRegisterSessionNotification, WTSUnRegisterSessionNotification, NOTIFY_FOR_THIS_SESSION,
};
use windows::Win32::System::SystemServices::GUID_CONSOLE_DISPLAY_STATE;
use windows::Win32::UI::WindowsAndMessaging::{
    CreateWindowExW, DefWindowProcW, DestroyWindow, RegisterClassW, WINDOW_EX_STYLE,
    DEVICE_NOTIFY_WINDOW_HANDLE, PBT_POWERSETTINGCHANGE, WM_CLIPBOARDUPDATE, WM_COPYDATA, WM_DISPLAYCHANGE, WM_HOTKEY,
    WM_POWERBROADCAST, WM_WTSSESSION_CHANGE, WNDCLASSW, WS_POPUP, WTS_SESSION_LOCK, WTS_SESSION_UNLOCK,
};

static MSG_SINK: Mutex<Option<EventSink>> = Mutex::new(None);

unsafe extern "system" fn msg_wnd_proc(
    hwnd: HWND,
    msg: u32,
    wparam: WPARAM,
    lparam: LPARAM,
) -> LRESULT {
    match msg {
        WM_COPYDATA => {
            if let Some(parts) = ipc::read_copydata(lparam) {
                if let Ok(g) = MSG_SINK.lock() {
                    if let Some(sink) = g.as_ref() {
                        sink.send(AppEvent::Ipc(parts));
                    }
                }
                return LRESULT(1);
            }
        }
        WM_HOTKEY => {
            let id = wparam.0 as i32;
            if let Ok(g) = MSG_SINK.lock() {
                if let Some(sink) = g.as_ref() {
                    if id == BOUNCE_HK_ID || id == BOUNCE_HK_ID + 1 {
                        sink.send(AppEvent::BounceHotkey);
                    } else {
                        sink.send(AppEvent::HotkeyPressed(id));
                    }
                }
            }
            return LRESULT(0);
        }
        WM_CLIPBOARDUPDATE => {
            if let Ok(g) = MSG_SINK.lock() {
                if let Some(sink) = g.as_ref() {
                    sink.send(AppEvent::ClipboardUpdated);
                }
            }
            return LRESULT(0);
        }
        WM_POWERBROADCAST => {
            if wparam.0 as u32 == PBT_POWERSETTINGCHANGE {
                // the display's state (registered in create): 0 off, 1 on, 2 dimmed
                let ps = lparam.0 as *const POWERBROADCAST_SETTING;
                if !ps.is_null() && (*ps).PowerSetting == GUID_CONSOLE_DISPLAY_STATE && (*ps).DataLength >= 4 {
                    let state = std::ptr::read_unaligned((*ps).Data.as_ptr() as *const u32);
                    crate::services::set_display_off(state == 0);
                }
                return LRESULT(1);
            }
            if let Ok(g) = MSG_SINK.lock() {
                if let Some(sink) = g.as_ref() {
                    sink.send(AppEvent::PowerBroadcast);
                }
            }
            return LRESULT(1);
        }
        WM_WTSSESSION_CHANGE => {
            match wparam.0 as u32 {
                WTS_SESSION_LOCK => crate::services::set_session_locked(true),
                WTS_SESSION_UNLOCK => crate::services::set_session_locked(false),
                _ => {}
            }
            return LRESULT(0);
        }
        WM_DISPLAYCHANGE => {
            if let Ok(g) = MSG_SINK.lock() {
                if let Some(sink) = g.as_ref() {
                    sink.send(AppEvent::DisplayChanged);
                }
            }
            return LRESULT(0);
        }
        _ => {}
    }
    DefWindowProcW(hwnd, msg, wparam, lparam)
}

pub struct WinMsgHost {
    pub hwnd: HWND,
    display_note: Option<HPOWERNOTIFY>,
}

impl WinMsgHost {
    pub fn create(sink: EventSink) -> Self {
        *MSG_SINK.lock().unwrap() = Some(sink);
        unsafe {
            let hinstance = GetModuleHandleW(None).unwrap_or_default();
            let cls_name = crate::ipc::MSG_CLASS;
            let wc = WNDCLASSW {
                lpfnWndProc: Some(msg_wnd_proc),
                hInstance: hinstance.into(),
                lpszClassName: cls_name,
                ..Default::default()
            };
            let _ = RegisterClassW(&wc);

            // Top-level invisible window that `--ipc` finds by class and title (`FindWindowW`). Both are
            // identifiers: they stay put if the display name (`APP_NAME`) changes, so scripts keep working.
            let hwnd = CreateWindowExW(
                WINDOW_EX_STYLE(0),
                cls_name,
                crate::ipc::MSG_TITLE,
                WS_POPUP,
                -32000,
                -32000,
                1,
                1,
                None,
                None,
                hinstance,
                None,
            )
            .unwrap_or_default();

            let mut display_note = None;
            if !hwnd.0.is_null() {
                let _ = AddClipboardFormatListener(hwnd);
                // the display going off and the session locking (Windows reports the display's
                // state at once, then each change)
                display_note =
                    RegisterPowerSettingNotification(HANDLE(hwnd.0), &GUID_CONSOLE_DISPLAY_STATE, DEVICE_NOTIFY_WINDOW_HANDLE).ok();
                let _ = WTSRegisterSessionNotification(hwnd, NOTIFY_FOR_THIS_SESSION);
            }
            Self { hwnd, display_note }
        }
    }
}

impl Drop for WinMsgHost {
    fn drop(&mut self) {
        if !self.hwnd.0.is_null() {
            unsafe {
                let _ = RemoveClipboardFormatListener(self.hwnd);
                if let Some(n) = self.display_note.take() {
                    let _ = UnregisterPowerSettingNotification(n);
                }
                let _ = WTSUnRegisterSessionNotification(self.hwnd);
                let _ = DestroyWindow(self.hwnd);
            }
        }
    }
}
