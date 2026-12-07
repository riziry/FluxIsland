//! Which Windows this is, and saying so plainly when it's too old.
//!
//! The island needs Windows 10 version 1809 (build 17763) or newer: Qt 6 does, and so do the media
//! session and notification APIs. On anything older the Qt runtime fails to load, and the app's
//! "its files don't belong together" message would send people looking in the wrong place.

use windows::core::{w, PCWSTR};
use windows::Win32::System::Registry::{RegGetValueW, HKEY_LOCAL_MACHINE, RRF_RT_REG_SZ};

/// Windows 10 version 1809.
pub const MIN_BUILD: u32 = 17763;

/// The Windows build number (26100 for Windows 11 24H2 …), from the registry, which answers
/// truthfully (GetVersionEx answers what the manifest lets it).
pub fn windows_build() -> Option<u32> {
    let mut buf = [0u16; 32];
    let mut size = (buf.len() * 2) as u32;
    unsafe {
        RegGetValueW(
            HKEY_LOCAL_MACHINE,
            w!("SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion"),
            w!("CurrentBuildNumber"),
            RRF_RT_REG_SZ,
            None,
            Some(buf.as_mut_ptr() as *mut _),
            Some(&mut size),
        )
        .ok()
        .ok()?;
    }
    let n = (size as usize / 2).min(buf.len());
    String::from_utf16_lossy(&buf[..n]).trim_end_matches('\0').trim().parse().ok()
}

/// True when this Windows can run the island. When it can't, says so (once, in a message box)
/// and returns false. An unreadable build number is given the benefit of the doubt.
pub fn supported_or_explain() -> bool {
    match windows_build() {
        Some(b) if b < MIN_BUILD => {
            crate::app_info::log_write(&format!("Windows build {} is older than {}: not starting", b, MIN_BUILD));
            let text: Vec<u16> = format!(
                "{} needs Windows 10 version 1809 or newer.\n\nThis PC runs Windows build {}. Windows Update can bring it up to date.",
                crate::app_info::APP_NAME,
                b
            )
            .encode_utf16()
            .chain(Some(0))
            .collect();
            let title: Vec<u16> = crate::app_info::APP_NAME.encode_utf16().chain(Some(0)).collect();
            unsafe {
                use windows::Win32::UI::WindowsAndMessaging::{MessageBoxW, MB_ICONINFORMATION, MB_OK};
                MessageBoxW(None, PCWSTR(text.as_ptr()), PCWSTR(title.as_ptr()), MB_OK | MB_ICONINFORMATION);
            }
            false
        }
        _ => true,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn this_windows_has_a_build_number_and_is_supported() {
        let b = windows_build().expect("CurrentBuildNumber");
        assert!(b >= MIN_BUILD, "build {}", b);
        assert!(supported_or_explain());
    }
}
