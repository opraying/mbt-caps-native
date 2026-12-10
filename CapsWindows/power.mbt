///|
/// Platform implementation of `opraying/caps/Power` (WindowsPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. WindowsPowerDriver (`GetSystemPowerStatus`, `GetLastInputInfo`, `SetThreadExecutionState`)
// ---------------------------------------------------------------------------

///|
#cfg(platform="windows")
#borrow(buf)
extern "C" fn win32_get_system_power_status(buf : Bytes) -> Int32 = "GetSystemPowerStatus"

///|
#cfg(not(platform="windows"))
fn win32_get_system_power_status(_buf : Bytes) -> Int32 {
  0
}

///|
#cfg(platform="windows")
#borrow(buf)
extern "C" fn win32_get_last_input_info(buf : Bytes) -> Int32 = "GetLastInputInfo"

///|
#cfg(not(platform="windows"))
fn win32_get_last_input_info(_buf : Bytes) -> Int32 {
  0
}

///|
/// Parse a 12-byte Win32 `SYSTEM_POWER_STATUS` buffer into `BatteryState`.
/// Exposed for unit tests across hosts.
pub fn parse_win32_system_power_status(buf : Bytes) -> @caps_power.BatteryState {
  if buf.length() < 4 {
    return @caps_power.BatteryState::new()
  }
  let ac_line = buf[0].to_int()
  let battery_flag = buf[1].to_int()
  let life_pct = buf[2].to_int()
  let system_status = buf[3].to_int()
  let level = if life_pct >= 0 && life_pct <= 100 {
    life_pct.to_double() / 100.0
  } else {
    1.0
  }
  let charging = ac_line == 1 || (battery_flag & 8) != 0
  let low_power_mode = (system_status & 1) != 0
  @caps_power.BatteryState::new(level~, charging~, low_power_mode~)
}

///|
/// Windows power, thermal, network, idle, and wake-lock driver using
/// `@Winbase.thread_execution_state` (`SetThreadExecutionState`) with fallback.
pub struct WindowsPowerDriver {
  priv headless : Bool
  priv fallback : @caps_power.MemoryPowerDriver
  priv mut disp_awake : Bool
  priv mut sys_awake : Bool
  priv mut last_exec_state : UInt32
}

///|
/// Create a new `WindowsPowerDriver`.
pub fn WindowsPowerDriver::new(headless~ : Bool = false) -> WindowsPowerDriver {
  {
    headless,
    fallback: @caps_power.MemoryPowerDriver::new(),
    disp_awake: false,
    sys_awake: false,
    last_exec_state: WIN32_ES_CONTINUOUS,
  }
}

///|
/// Inspect the most recently computed Win32 `SetThreadExecutionState` flags.
pub fn WindowsPowerDriver::last_execution_state(
  self : WindowsPowerDriver,
) -> UInt32 {
  self.last_exec_state
}

///|
/// Access the underlying in-memory state for deterministic simulation in tests.
pub fn WindowsPowerDriver::fallback(
  self : WindowsPowerDriver,
) -> @caps_power.MemoryPowerDriver {
  self.fallback
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn battery(self) {
  if self.headless {
    return @caps_power.PowerDriver::battery(self.fallback)
  }
  if !win_desktop_supported() {
    return @caps_power.BatteryState::new()
  }
  let buf = Bytes::make(12, b'\x00')
  if win32_get_system_power_status(buf) != 0 {
    parse_win32_system_power_status(buf)
  } else {
    @caps_power.BatteryState::new()
  }
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn thermal_state(
  self,
) {
  if self.headless {
    @caps_power.PowerDriver::thermal_state(self.fallback)
  } else {
    @caps_power.ThermalState::Nominal
  }
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn set_keep_awake(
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
    self.last_exec_state = windows_execution_state_flags(disp, sys)
    return ok
  }
  if !win_desktop_supported() {
    return false
  }
  match kind {
    @caps_power.WakeLockKind::Display => self.disp_awake = enabled
    @caps_power.WakeLockKind::System => self.sys_awake = enabled
  }
  let flags = windows_execution_state_flags(self.disp_awake, self.sys_awake)
  self.last_exec_state = flags
  @Winbase.thread_execution_state(flags) != 0U
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn is_keep_awake(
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
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn network_status(
  self,
) {
  if self.headless {
    @caps_power.PowerDriver::network_status(self.fallback)
  } else {
    @caps_power.NetworkStatus::new(
      online=false,
      kind=@caps_power.NetworkKind::Offline,
    )
  }
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn on_network_change(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_network_change(self.fallback, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_lifecycle(self.fallback, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for WindowsPowerDriver with fn idle_seconds(
  self,
) {
  if self.headless {
    return @caps_power.PowerDriver::idle_seconds(self.fallback)
  }
  if !win_desktop_supported() {
    return 0.0
  }
  // LASTINPUTINFO: { UINT cbSize = 8; DWORD dwTime; }
  let buf = Bytes::from_array([
    b'\x08', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
  ])
  if win32_get_last_input_info(buf) == 0 {
    return 0.0
  }
  let last_tick : UInt32 = buf[4].to_uint() |
    (buf[5].to_uint() << 8) |
    (buf[6].to_uint() << 16) |
    (buf[7].to_uint() << 24)
  let now_tick = @Sysinfoapi.tick_ms()
  let delta_ms = now_tick - last_tick
  delta_ms.to_double() / 1000.0
}

// ---------------------------------------------------------------------------
// 2. WindowsLocationDriver
// ---------------------------------------------------------------------------

///|
/// Windows location & geofencing driver (`Windows.Devices.Geolocation` bridge
/// with host-safe `MemoryLocationDriver` fallback).
