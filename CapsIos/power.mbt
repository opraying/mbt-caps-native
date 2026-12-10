///|
/// Platform implementation of `opraying/caps/Power` (IosPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosPowerDriver {
  headless : Bool
  mem : @caps_power.MemoryPowerDriver
  fallback : &@caps_power.PowerDriver
  mut system_activity : @Foundation.NSObject?
}

///|
pub fn IosPowerDriver::new(headless~ : Bool = false) -> IosPowerDriver {
  let mem = @caps_power.MemoryPowerDriver::new()
  { headless, mem, fallback: mem, system_activity: None, }
}

///|
pub fn IosPowerDriver::notify_network_change(
  self : IosPowerDriver,
  status : @caps_power.NetworkStatus,
) -> Unit {
  self.mem.set_network_status(status)
}

///|
pub fn IosPowerDriver::notify_lifecycle(
  self : IosPowerDriver,
  ev : @caps_power.PowerLifecycleEvent,
) -> Unit {
  self.mem.emit_lifecycle(ev)
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn battery(self) {
  if self.headless {
    return self.fallback.battery()
  }
  if !ios_native_active(self.headless) {
    return @caps_power.BatteryState::new()
  }
  let dev = @UIKit.UIDevice::current_device()
  dev.set_battery_monitoring_enabled(true)
  let raw_level = dev.battery_level()
  let level = if raw_level < 0.0 { 1.0 } else { raw_level }
  let bstate = dev.battery_state()
  let charging = bstate == @UIKit.UIDeviceBatteryState::charging() ||
    bstate == @UIKit.UIDeviceBatteryState::full()
  let low_power_mode = @Foundation.NSProcessInfo::process_info().is_low_power_mode_enabled()
  { level, charging, low_power_mode, }
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn thermal_state(self) {
  if self.headless {
    return self.fallback.thermal_state()
  }
  if !ios_native_active(self.headless) {
    return @caps_power.ThermalState::Nominal
  }
  let st = @Foundation.NSProcessInfo::process_info().thermal_state()
  if st == @Foundation.NSProcessInfoThermalState::critical() {
    @caps_power.ThermalState::Critical
  } else if st == @Foundation.NSProcessInfoThermalState::serious() {
    @caps_power.ThermalState::Serious
  } else if st == @Foundation.NSProcessInfoThermalState::fair() {
    @caps_power.ThermalState::Fair
  } else {
    @caps_power.ThermalState::Nominal
  }
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  if self.headless {
    return self.fallback.set_keep_awake(kind, enabled)
  }
  if !ios_native_active(self.headless) {
    return false
  }
  match kind {
    Display =>
      match @UIKit.UIApplication::shared_application() {
        Some(app) => {
          app.set_idle_timer_disabled(enabled)
          true
        }
        None => false
      }
    System => {
      let info = @Foundation.NSProcessInfo::process_info()
      if enabled {
        if self.system_activity is None {
          let tok = info.begin_activity_with_options(
            @Foundation.NSActivityOptions::idle_system_sleep_disabled(),
            reason="app-ios-system-keep-awake",
          )
          self.system_activity = Some(tok)
        }
      } else {
        match self.system_activity {
          Some(tok) => {
            info.end_activity(tok)
            self.system_activity = None
          }
          None => ()
        }
      }
      true
    }
  }
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  if self.headless {
    return self.fallback.is_keep_awake(kind)
  }
  if !ios_native_active(self.headless) {
    return false
  }
  match kind {
    Display =>
      match @UIKit.UIApplication::shared_application() {
        Some(app) => app.is_idle_timer_disabled()
        None => false
      }
    System => !(self.system_activity is None)
  }
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn network_status(self) {
  self.fallback.network_status()
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn on_network_change(
  self,
  cb,
) {
  self.fallback.on_network_change(cb)
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  self.fallback.on_lifecycle(cb)
}

///|
pub impl @caps_power.PowerDriver for IosPowerDriver with fn idle_seconds(self) {
  if self.headless {
    self.fallback.idle_seconds()
  } else {
    0.0
  }
}

// ============================================================================
// 6. Background (`UIApplication` short tasks + `BGTaskScheduler` periodic)
// ============================================================================

///|
