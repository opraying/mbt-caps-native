///|
/// Platform implementation of `opraying/caps/Power` (LinuxPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. LinuxPowerDriver
// ---------------------------------------------------------------------------

///|
/// Linux power, network, and wake-lock driver backed by `@Gio.PowerProfileMonitor`,
/// `@Gio.NetworkMonitor`, and XDG Desktop Portal `Inhibit` flags with fallback.
pub struct LinuxPowerDriver {
  priv headless : Bool
  priv fallback : @caps_power.MemoryPowerDriver
  priv mut disp_awake : Bool
  priv mut sys_awake : Bool
  priv mut last_inhibit : UInt32
}

///|
/// Create a new `LinuxPowerDriver`.
pub fn LinuxPowerDriver::new(headless~ : Bool = false) -> LinuxPowerDriver {
  {
    headless,
    fallback: @caps_power.MemoryPowerDriver::new(),
    disp_awake: false,
    sys_awake: false,
    last_inhibit: 0U,
  }
}

///|
/// Inspect the most recently computed XDG Portal `Inhibit` bitmask.
pub fn LinuxPowerDriver::last_inhibit_flags(self : LinuxPowerDriver) -> UInt32 {
  self.last_inhibit
}

///|
/// Access the underlying `MemoryPowerDriver` for test simulation.
pub fn LinuxPowerDriver::fallback(
  self : LinuxPowerDriver,
) -> @caps_power.MemoryPowerDriver {
  self.fallback
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn battery(self) {
  if self.headless {
    return @caps_power.PowerDriver::battery(self.fallback)
  }
  if linux_ecosystem_native_host() {
    let saver = @Gio.PowerProfileMonitor::dup_default().power_saver_enabled()
    @caps_power.BatteryState::new(low_power_mode=saver)
  } else {
    @caps_power.BatteryState::new()
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn thermal_state(
  self,
) {
  if self.headless {
    @caps_power.PowerDriver::thermal_state(self.fallback)
  } else {
    @caps_power.ThermalState::Nominal
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  if self.headless {
    let ok = @caps_power.PowerDriver::set_keep_awake(
      self.fallback,
      kind,
      enabled,
    )
    let disp = @caps_power.PowerDriver::is_keep_awake(
      self.fallback,
      @caps_power.WakeLockKind::Display,
    )
    let sys = @caps_power.PowerDriver::is_keep_awake(
      self.fallback,
      @caps_power.WakeLockKind::System,
    )
    self.last_inhibit = linux_inhibit_flags(disp, sys)
    return ok
  }
  match kind {
    @caps_power.WakeLockKind::Display => self.disp_awake = enabled
    @caps_power.WakeLockKind::System => self.sys_awake = enabled
  }
  self.last_inhibit = linux_inhibit_flags(self.disp_awake, self.sys_awake)
  false
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  if self.headless {
    return @caps_power.PowerDriver::is_keep_awake(self.fallback, kind)
  }
  match kind {
    @caps_power.WakeLockKind::Display => self.disp_awake
    @caps_power.WakeLockKind::System => self.sys_awake
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn network_status(
  self,
) {
  if self.headless {
    return @caps_power.PowerDriver::network_status(self.fallback)
  }
  if linux_ecosystem_native_host() {
    let mon = @Gio.NetworkMonitor::get_default()
    gio_connectivity_to_network_status(
      mon.network_available(),
      mon.network_metered(),
      mon.connectivity(),
    )
  } else {
    @caps_power.NetworkStatus::new(
      online=false,
      kind=@caps_power.NetworkKind::Offline,
    )
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn on_network_change(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_network_change(self.fallback, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_lifecycle(self.fallback, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for LinuxPowerDriver with fn idle_seconds(self) {
  if self.headless {
    @caps_power.PowerDriver::idle_seconds(self.fallback)
  } else {
    0.0
  }
}

// ---------------------------------------------------------------------------
// 2. LinuxLocationDriver
// ---------------------------------------------------------------------------

///|
/// Linux location & geofencing driver (XDG Portal Location / GeoClue2 bridge
/// with host-safe `MemoryLocationDriver` fallback).
