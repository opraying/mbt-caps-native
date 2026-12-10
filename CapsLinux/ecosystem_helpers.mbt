///|
/// Linux ecosystem capability drivers over `opraying/linux` (`Gio`, `Portal`,
/// `GLib`, `Gdk`) with deterministic host-safe `Memory*Driver` fallbacks when
/// running headless or without an active Linux desktop session.

///|
#cfg(platform="linux")
fn linux_ecosystem_native_host() -> Bool {
  true
}

///|
#cfg(not(platform="linux"))
fn linux_ecosystem_native_host() -> Bool {
  false
}

///|
/// Compute XDG Desktop Portal `Inhibit` bitmask for display/system wake locks.
pub fn linux_inhibit_flags(keep_display : Bool, keep_system : Bool) -> UInt32 {
  let mut flags = 0U
  if keep_display {
    flags = flags | @Portal.inhibit_idle
  }
  if keep_system {
    flags = flags | @Portal.inhibit_suspend
  }
  flags
}

///|
/// Map `@Gio.NetworkMonitor` readings into a portable `@caps_power.NetworkStatus`.
pub fn gio_connectivity_to_network_status(
  available : Bool,
  metered : Bool,
  connectivity : @Gio.NetworkConnectivity,
) -> @caps_power.NetworkStatus {
  match connectivity {
    @Gio.NetworkConnectivity::Full | @Gio.NetworkConnectivity::Portal =>
      @caps_power.NetworkStatus::new(
        online=available,
        kind=if available {
          @caps_power.NetworkKind::Ethernet
        } else {
          @caps_power.NetworkKind::Offline
        },
        metered~,
        constrained=metered,
      )
    @Gio.NetworkConnectivity::Limited =>
      @caps_power.NetworkStatus::new(
        online=available,
        kind=if available {
          @caps_power.NetworkKind::Other
        } else {
          @caps_power.NetworkKind::Offline
        },
        metered~,
        constrained=true,
      )
    @Gio.NetworkConnectivity::Local | @Gio.NetworkConnectivity::Unknown(_) =>
      @caps_power.NetworkStatus::new(
        online=false,
        kind=@caps_power.NetworkKind::Offline,
        metered~,
        constrained=false,
      )
  }
}
