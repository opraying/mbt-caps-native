///|
/// Platform implementation of `opraying/caps/Power` (WatchOsPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsPowerDriver {
  mut extended_session : @WatchKit.WKExtendedRuntimeSession?
  mut current_network : @caps_power.NetworkStatus
  network_listeners : Array[(@caps_power.NetworkStatus) -> Unit]
  lifecycle_listeners : Array[(@caps_power.PowerLifecycleEvent) -> Unit]
}

///|
pub fn WatchOsPowerDriver::new() -> WatchOsPowerDriver {
  {
    extended_session: None,
    current_network: @caps_power.NetworkStatus::new(
      online=true,
      kind=@caps_power.NetworkKind::Other,
    ),
    network_listeners: [],
    lifecycle_listeners: [],
  }
}

///|
pub fn WatchOsPowerDriver::notify_network_change(
  self : WatchOsPowerDriver,
  status : @caps_power.NetworkStatus,
) -> Unit {
  self.current_network = status
  for cb in self.network_listeners {
    cb(status)
  }
}

///|
pub fn WatchOsPowerDriver::notify_lifecycle(
  self : WatchOsPowerDriver,
  ev : @caps_power.PowerLifecycleEvent,
) -> Unit {
  for cb in self.lifecycle_listeners {
    cb(ev)
  }
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn battery(_self) {
  let low_power_mode = @Foundation.NSProcessInfo::process_info().is_low_power_mode_enabled()
  if !is_watchkit_available() {
    return @caps_power.BatteryState::new(
      level=-1.0,
      charging=false,
      low_power_mode~,
    )
  }
  let dev = @WatchKit.WKInterfaceDevice::current_device()
  dev.set_battery_monitoring_enabled(true)
  let level = dev.battery_level()
  let st = @Objc2Runtime.enum_to_i64(dev.battery_state())
  let charging = st == @WatchKit.WKInterfaceDeviceBatteryStateCharging ||
    st == @WatchKit.WKInterfaceDeviceBatteryStateFull
  @caps_power.BatteryState::new(level~, charging~, low_power_mode~)
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn thermal_state(
  _self,
) {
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
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn set_keep_awake(
  self,
  _kind,
  enabled,
) {
  if !is_watchkit_available() ||
    @WatchKit.WKExtendedRuntimeSession::static_class() is None {
    return false
  }
  if enabled {
    if self.extended_session is None {
      let sess = @WatchKit.WKExtendedRuntimeSession::session()
      sess.start()
      self.extended_session = Some(sess)
    }
    true
  } else {
    match self.extended_session {
      Some(sess) => {
        sess.invalidate()
        self.extended_session = None
      }
      None => ()
    }
    true
  }
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn is_keep_awake(
  self,
  _kind,
) {
  self.extended_session is Some(_)
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn network_status(
  self,
) {
  self.current_network
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn on_network_change(
  self,
  cb,
) {
  self.network_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  self.lifecycle_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for WatchOsPowerDriver with fn idle_seconds(
  _self,
) {
  0.0
}

///|
/// Register `NSNotificationCenter` observers for watchOS foreground/background
/// `WKApplication` lifecycle transitions.
pub fn observe_watchos_lifecycle(
  on_event : (@caps_power.PowerLifecycleEvent) -> Unit,
) -> Array[@Objc2Runtime.Subscription] {
  if !is_watchkit_available() {
    return []
  }
  let nc = @Foundation.NSNotificationCenter::default_center()
  [
    nc.on_notification("WKApplicationDidBecomeActiveNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Resume)
    }),
    nc.on_notification("WKApplicationDidEnterBackgroundNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Suspend)
    }),
  ]
}

// ============================================================================
// 4. Health (`HealthKit` `HKHealthStore`)
// ============================================================================

///|
