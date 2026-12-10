///|
/// Platform implementation of `opraying/caps/Power` (TvOsPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsPowerDriver {
  priv mem : @caps_power.MemoryPowerDriver?
  priv mut system_activity : @Foundation.NSObject?
  priv mut display_keep_awake : Bool
}

///|
pub fn TvOsPowerDriver::new(headless~ : Bool = false) -> TvOsPowerDriver {
  let mem = if headless {
    Some(
      @caps_power.MemoryPowerDriver::new(
        battery=@caps_power.BatteryState::new(
          level=1.0,
          charging=true,
          low_power_mode=false,
        ),
      ),
    )
  } else {
    None
  }
  { mem, system_activity: None, display_keep_awake: false, }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn battery(self) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::battery(m)
    None =>
      // Apple TV is AC-powered (no internal battery).
      @caps_power.BatteryState::new(
        level=1.0,
        charging=true,
        low_power_mode=false,
      )
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn thermal_state(self) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::thermal_state(m)
    None => {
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
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  match self.mem {
    Some(m) => return @caps_power.PowerDriver::set_keep_awake(m, kind, enabled)
    None => ()
  }
  match kind {
    Display => {
      self.display_keep_awake = enabled
      if is_uikit_available() {
        match @UIKit.UIApplication::shared_application() {
          Some(app) => {
            app.set_idle_timer_disabled(enabled)
            true
          }
          None => false
        }
      } else {
        true
      }
    }
    System => {
      let info = @Foundation.NSProcessInfo::process_info()
      if enabled {
        if self.system_activity is None {
          let tok = info.begin_activity_with_options(
            @Foundation.NSActivityOptions::idle_system_sleep_disabled(),
            reason="caps-tvos-system-keep-awake",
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
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::is_keep_awake(m, kind)
    None =>
      match kind {
        Display =>
          if is_uikit_available() {
            match @UIKit.UIApplication::shared_application() {
              Some(app) => app.is_idle_timer_disabled()
              None => self.display_keep_awake
            }
          } else {
            self.display_keep_awake
          }
        System => !(self.system_activity is None)
      }
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn network_status(
  self,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::network_status(m)
    None =>
      @caps_power.NetworkStatus::new(
        online=true,
        kind=@caps_power.NetworkKind::Ethernet,
      )
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn on_network_change(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::on_network_change(m, cb)
    None => ignore(cb)
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::on_lifecycle(m, cb)
    None => ignore(cb)
  }
}

///|
pub impl @caps_power.PowerDriver for TvOsPowerDriver with fn idle_seconds(self) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::idle_seconds(m)
    None => 0.0
  }
}

///|
/// Register `NSNotificationCenter` observers for tvOS foreground/background
/// application lifecycle transitions.
pub fn observe_tvos_lifecycle(
  on_event : (@caps_power.PowerLifecycleEvent) -> Unit,
) -> Array[@Objc2Runtime.Subscription] {
  if !is_uikit_available() {
    return []
  }
  let nc = @Foundation.NSNotificationCenter::default_center()
  [
    nc.on_notification("UIApplicationDidBecomeActiveNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Resume)
    }),
    nc.on_notification("UIApplicationDidEnterBackgroundNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Suspend)
    }),
  ]
}

///|
