///|
/// Platform implementation of `opraying/caps/Power` (MacosPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosPowerDriver {
  headless : Bool
  mem : @caps_power.MemoryPowerDriver
  fallback : &@caps_power.PowerDriver
  mut display_activity : @Foundation.NSObject?
  mut system_activity : @Foundation.NSObject?
}

///|
pub fn MacosPowerDriver::new(headless~ : Bool = false) -> MacosPowerDriver {
  let mem = @caps_power.MemoryPowerDriver::new()
  {
    headless,
    mem,
    fallback: mem,
    display_activity: None,
    system_activity: None,
  }
}

///|
pub fn MacosPowerDriver::notify_network_change(
  self : MacosPowerDriver,
  status : @caps_power.NetworkStatus,
) -> Unit {
  self.mem.set_network_status(status)
}

///|
pub fn MacosPowerDriver::notify_lifecycle(
  self : MacosPowerDriver,
  ev : @caps_power.PowerLifecycleEvent,
) -> Unit {
  self.mem.emit_lifecycle(ev)
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn battery(self) {
  if self.headless {
    return self.fallback.battery()
  }
  let low_power = @Foundation.NSProcessInfo::process_info().is_low_power_mode_enabled()
  @caps_power.BatteryState::new(low_power_mode=low_power)
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn thermal_state(
  self,
) {
  if self.headless {
    return self.fallback.thermal_state()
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
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  if self.headless {
    return self.fallback.set_keep_awake(kind, enabled)
  }
  let info = @Foundation.NSProcessInfo::process_info()
  match kind {
    Display => {
      if enabled {
        if self.display_activity is None {
          let tok = info.begin_activity_with_options(
            @Foundation.NSActivityOptions::idle_display_sleep_disabled(),
            reason="app-display-keep-awake",
          )
          self.display_activity = Some(tok)
        }
      } else {
        match self.display_activity {
          Some(tok) => {
            info.end_activity(tok)
            self.display_activity = None
          }
          None => ()
        }
      }
      true
    }
    System => {
      if enabled {
        if self.system_activity is None {
          let tok = info.begin_activity_with_options(
            @Foundation.NSActivityOptions::idle_system_sleep_disabled(),
            reason="app-system-keep-awake",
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
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  if self.headless {
    return self.fallback.is_keep_awake(kind)
  }
  match kind {
    Display => !(self.display_activity is None)
    System => !(self.system_activity is None)
  }
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn network_status(
  self,
) {
  self.fallback.network_status()
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn on_network_change(
  self,
  cb,
) {
  self.fallback.on_network_change(cb)
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  self.fallback.on_lifecycle(cb)
}

///|
pub impl @caps_power.PowerDriver for MacosPowerDriver with fn idle_seconds(self) {
  if self.headless {
    return self.fallback.idle_seconds()
  }
  if @CoreGraphics.cg_event_source_seconds_since_last_event_type_available() {
    @CoreGraphics.cg_event_source_seconds_since_last_event_type(
      @CoreGraphics.CGEventSourceStateID::combined_session_state(),
      @CoreGraphics.CGEventType::from_raw(0xFFFFFFFFL),
    ) catch {
      _ => 0.0
    }
  } else {
    0.0
  }
}

// ============================================================================
// 6. Background (`NSProcessInfo` activities + `NSBackgroundActivityScheduler`)
// ============================================================================

///|
