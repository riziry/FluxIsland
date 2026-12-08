// Wi-Fi / Ethernet adapter status + SSID & WinRT Bluetooth Classic + BLE DeviceWatcher.
use crate::services::{AppEvent, EventSink};
use regex::Regex;
use std::collections::HashMap;
use std::process::Command;
use std::ffi::c_void;
use std::sync::mpsc::{channel, Sender};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};
use windows::Devices::Bluetooth::{
    BluetoothConnectionStatus, BluetoothDevice, BluetoothLEDevice,
};
use windows::Devices::Enumeration::{DeviceInformation, DeviceInformationUpdate, DeviceWatcher};
use windows::Foundation::TypedEventHandler;
use windows::Win32::Foundation::{ERROR_BUFFER_OVERFLOW, HANDLE, NO_ERROR};
use windows::Win32::NetworkManagement::IpHelper::{
    GetAdaptersAddresses, NotifyRouteChange2, NotifyUnicastIpAddressChange, GAA_FLAG_INCLUDE_GATEWAYS,
    IF_TYPE_ETHERNET_CSMACD, IF_TYPE_IEEE80211, IP_ADAPTER_ADDRESSES_LH, MIB_IPFORWARD_ROW2,
    MIB_NOTIFICATION_TYPE, MIB_UNICASTIPADDRESS_ROW,
};
use windows::Win32::NetworkManagement::Ndis::IfOperStatusUp;
use windows::Win32::Networking::WinSock::AF_UNSPEC;

/// Wakes the network watcher: Windows calls these on its own threads when an IP address or a
/// route comes or goes (joining or leaving a network always changes both).
static NET_WAKE: Mutex<Option<Sender<()>>> = Mutex::new(None);

unsafe extern "system" fn on_address_change(_: *const c_void, _: *const MIB_UNICASTIPADDRESS_ROW, _: MIB_NOTIFICATION_TYPE) {
    poke_net_watcher();
}

unsafe extern "system" fn on_route_change(_: *const c_void, _: *const MIB_IPFORWARD_ROW2, _: MIB_NOTIFICATION_TYPE) {
    poke_net_watcher();
}

fn poke_net_watcher() {
    if let Ok(g) = NET_WAKE.lock() {
        if let Some(tx) = g.as_ref() {
            let _ = tx.send(());
        }
    }
}

/// Asks Windows to report address and route changes. False when it can't (then the watcher polls).
fn watch_network_changes(tx: Sender<()>) -> bool {
    *NET_WAKE.lock().unwrap() = Some(tx);
    let mut h_addr = HANDLE::default();
    let mut h_route = HANDLE::default();
    unsafe {
        // (the handles live as long as the app: the watcher never stops)
        let a = NotifyUnicastIpAddressChange(AF_UNSPEC, Some(on_address_change), None, false, &mut h_addr);
        let r = NotifyRouteChange2(AF_UNSPEC, Some(on_route_change), std::ptr::null(), false, &mut h_route);
        a == NO_ERROR && r == NO_ERROR
    }
}

/// Without change reports from Windows: how often the adapters are looked at.
const NET_POLL: Duration = Duration::from_secs(3);
/// With them: the adapters are still looked at this often, in case a report went missing.
const NET_SAFETY_POLL: Duration = Duration::from_secs(60);
/// A change comes as a burst (addresses, then routes, then IPv6): wait for it to settle.
const NET_SETTLE: Duration = Duration::from_millis(1500);
/// The Wi-Fi name means starting `netsh`: not more often than this unless the connection changed.
const SSID_MIN_GAP: Duration = Duration::from_secs(5);

/// Reports Wi-Fi / Ethernet / offline changes. Event-driven: the adapters are read when Windows
/// says an address or route changed, and the Wi-Fi name (a `netsh` run, ~0.1 s) only then, never on
/// a timer. Polling `netsh` every 3 s was most of what the island cost on a Wi-Fi PC while idle.
pub fn start_network_monitor(sink: EventSink) {
    thread::spawn(move || {
        let (tx, rx) = channel::<()>();
        let watching = watch_network_changes(tx);
        let mut last: Option<String> = None;
        let mut last_state = String::new();
        let mut ssid = String::new();
        let mut ssid_at: Option<Instant> = None;
        // the first look counts as a change (the Wi-Fi name is read once at start)
        let mut reported = true;
        loop {
            let state = adapter_state();
            if state != "wifi" {
                ssid.clear();
            } else if state != last_state
                || (reported && ssid_at.map_or(true, |t| t.elapsed() >= SSID_MIN_GAP))
            {
                ssid = query_wifi_ssid();
                ssid_at = Some(Instant::now());
            }
            last_state = state.to_string();
            let key = format!("{}:{}", state, ssid);
            if last.as_ref().is_some_and(|prev| prev != &key) {
                sink.send(AppEvent::NetworkChanged { state: state.to_string(), ssid: ssid.clone() });
            }
            // (the first look is the baseline: no toast at startup)
            last = Some(key);

            reported = if watching {
                match rx.recv_timeout(NET_SAFETY_POLL) {
                    Ok(()) => {
                        thread::sleep(NET_SETTLE);
                        while rx.try_recv().is_ok() {}
                        true
                    }
                    Err(_) => false,
                }
            } else {
                thread::sleep(NET_POLL);
                false
            };
        }
    });
}

/// "wifi", "eth" or "off": the first adapter that's up with a gateway (virtual ones don't count).
fn adapter_state() -> &'static str {
    unsafe {
        let mut size = 32768u32;
        let mut buf = vec![0u8; size as usize];
        let mut rc = GetAdaptersAddresses(
            AF_UNSPEC.0 as u32,
            GAA_FLAG_INCLUDE_GATEWAYS,
            None,
            Some(buf.as_mut_ptr() as *mut IP_ADAPTER_ADDRESSES_LH),
            &mut size,
        );
        if rc == ERROR_BUFFER_OVERFLOW.0 {
            buf.resize(size as usize, 0);
            rc = GetAdaptersAddresses(
                AF_UNSPEC.0 as u32,
                GAA_FLAG_INCLUDE_GATEWAYS,
                None,
                Some(buf.as_mut_ptr() as *mut IP_ADAPTER_ADDRESSES_LH),
                &mut size,
            );
        }
        if rc != 0 {
            return "off";
        }

        let mut state = "off";
        let mut cur = buf.as_ptr() as *const IP_ADAPTER_ADDRESSES_LH;
        while !cur.is_null() {
            let a = &*cur;
            if a.OperStatus == IfOperStatusUp && !a.FirstGatewayAddress.is_null() {
                let desc = a.Description.to_string().unwrap_or_default();
                let friendly = a.FriendlyName.to_string().unwrap_or_default();
                let low = format!("{} {}", desc, friendly).to_ascii_lowercase();
                let virtual_nic = [
                    "virtual",
                    "hyper-v",
                    "vmware",
                    "loopback",
                    "bluetooth",
                    "tap-",
                    "wsl",
                ]
                .iter()
                .any(|v| low.contains(v));

                if !virtual_nic {
                    if a.IfType == IF_TYPE_IEEE80211 {
                        state = "wifi";
                        break;
                    } else if a.IfType == IF_TYPE_ETHERNET_CSMACD {
                        state = "eth";
                    }
                }
            }
            cur = a.Next;
        }
        state
    }
}

fn query_wifi_ssid() -> String {
    // (netsh answers at once, unless the WLAN service is stuck: then the network watcher would be)
    let Ok(out) = crate::proc::output_with_timeout(
        Command::new("netsh").args(["wlan", "show", "interfaces"]),
        Duration::from_secs(5),
    ) else {
        return String::new();
    };
    let text = out.stdout_text();
    if let Ok(re) = Regex::new(r"(?m)^\s*SSID\s*:\s*(.+)$") {
        if let Some(cap) = re.captures(&text) {
            return cap[1].trim().to_string();
        }
    }
    String::new()
}

pub struct BluetoothService {
    _watchers: Vec<DeviceWatcher>,
    pub available: bool,
}

impl BluetoothService {
    pub fn new(sink: EventSink) -> Self {
        let names: Arc<Mutex<HashMap<String, String>>> = Arc::new(Mutex::new(HashMap::new()));
        let mut watchers = Vec::new();

        let mut selectors = Vec::new();
        if let Ok(s1) =
            BluetoothDevice::GetDeviceSelectorFromConnectionStatus(BluetoothConnectionStatus::Connected)
        {
            selectors.push(s1);
        }
        if let Ok(s2) = BluetoothLEDevice::GetDeviceSelectorFromConnectionStatus(
            BluetoothConnectionStatus::Connected,
        ) {
            selectors.push(s2);
        }

        for aqs in selectors {
            let Ok(w) = DeviceInformation::CreateWatcherAqsFilter(&aqs) else {
                continue;
            };
            let ready = Arc::new(std::sync::atomic::AtomicBool::new(false));

            {
                let names = names.clone();
                let ready = ready.clone();
                let sink = sink.clone();
                let _ = w.Added(&TypedEventHandler::<DeviceWatcher, DeviceInformation>::new(
                    move |_, info| {
                        if let Some(info) = info {
                            let id = info.Id().map(|s| s.to_string()).unwrap_or_default();
                            let name = info.Name().map(|s| s.to_string()).unwrap_or_default();
                            if !id.is_empty() {
                                let mut map = names.lock().unwrap();
                                let known = map.contains_key(&id);
                                map.insert(id, name.clone());
                                drop(map);
                                if ready.load(std::sync::atomic::Ordering::SeqCst)
                                    && !known
                                    && !name.is_empty()
                                {
                                    sink.send(AppEvent::BluetoothChanged {
                                        name,
                                        connected: true,
                                    });
                                }
                            }
                        }
                        Ok(())
                    },
                ));
            }

            {
                let names = names.clone();
                let sink = sink.clone();
                let _ = w.Removed(
                    &TypedEventHandler::<DeviceWatcher, DeviceInformationUpdate>::new(
                        move |_, upd| {
                            if let Some(upd) = upd {
                                let id = upd.Id().map(|s| s.to_string()).unwrap_or_default();
                                let removed = names.lock().unwrap().remove(&id);
                                if let Some(name) = removed {
                                    if !name.is_empty() {
                                        sink.send(AppEvent::BluetoothChanged {
                                            name,
                                            connected: false,
                                        });
                                    }
                                }
                            }
                            Ok(())
                        },
                    ),
                );
            }

            {
                let ready = ready.clone();
                let _ = w.EnumerationCompleted(&TypedEventHandler::<
                    DeviceWatcher,
                    windows::core::IInspectable,
                >::new(move |_, _| {
                    ready.store(true, std::sync::atomic::Ordering::SeqCst);
                    Ok(())
                }));
            }

            if w.Start().is_ok() {
                watchers.push(w);
            }
        }

        let available = !watchers.is_empty();
        Self {
            _watchers: watchers,
            available,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // Registers the change reports and prints what the watcher sees, then each report as it
    // comes (turn Wi-Fi off and on meanwhile to see some): `PROBE_SECS=20 cargo test
    // live_network_watch -- --ignored --nocapture`
    #[test]
    #[ignore]
    fn live_network_watch() {
        let (tx, rx) = channel();
        println!("change reports registered: {}", watch_network_changes(tx));
        let t = Instant::now();
        let state = adapter_state();
        println!("adapters: {} ({} ms)", state, t.elapsed().as_millis());
        if state == "wifi" {
            let t = Instant::now();
            let ssid = query_wifi_ssid();
            println!("wifi name: {} ({} ms)", if ssid.is_empty() { "(none given)" } else { "(known)" }, t.elapsed().as_millis());
        }
        let secs: u64 = std::env::var("PROBE_SECS").ok().and_then(|s| s.parse().ok()).unwrap_or(10);
        let t0 = Instant::now();
        let mut n = 0;
        while t0.elapsed() < Duration::from_secs(secs) {
            if rx.recv_timeout(Duration::from_millis(250)).is_ok() {
                n += 1;
                println!("{:5.1}s report · adapters: {}", t0.elapsed().as_secs_f64(), adapter_state());
            }
        }
        println!("{} reports in {} s", n, secs);
    }
}
