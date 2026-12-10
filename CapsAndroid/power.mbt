///|
/// Platform implementation of `opraying/caps/Power` (AndroidPowerDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidPowerDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_power.MemoryPowerDriver
  priv mut display_keep_awake : Bool
  priv mut system_wake_lock : @AndroidOs.PowerManager_WakeLock?
}

///|
pub fn AndroidPowerDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidPowerDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_power.MemoryPowerDriver::new(),
    display_keep_awake: false,
    system_wake_lock: None,
  }
}

///|
fn AndroidPowerDriver::power_manager(
  self : AndroidPowerDriver,
) -> @AndroidOs.PowerManager? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) =>
      match ctx.get_system_service(@AndroidContent.Context_POWER_SERVICE) {
        Some(svc) =>
          Some(@AndroidOs.PowerManager::from_jobject(svc.as_jobject()))
        None => None
      }
    None => None
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn battery(self) {
  if self.headless {
    return @caps_power.PowerDriver::battery(self.mem)
  }
  if @JniRuntime.is_android() {
    match resolve_android_context(self.context, self.activity) {
      Some(ctx) => {
        let low_power = match self.power_manager() {
          Some(pm) => pm.is_power_save_mode()
          None => false
        }
        match ctx.get_system_service(@AndroidContent.Context_BATTERY_SERVICE) {
          Some(svc) => {
            let bm = @AndroidOs.BatteryManager::from_jobject(svc.as_jobject())
            let pct = bm.get_int_property(
              @AndroidOs.BatteryManager_BATTERY_PROPERTY_CAPACITY,
            )
            let level = if pct < 0 || pct > 100 {
              1.0
            } else {
              pct.to_double() / 100.0
            }
            return {
              level,
              charging: bm.is_charging(),
              low_power_mode: low_power,
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  @caps_power.BatteryState::new()
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn thermal_state(
  self,
) {
  if self.headless {
    return @caps_power.PowerDriver::thermal_state(self.mem)
  }
  match self.power_manager() {
    Some(pm) if @AndroidOs.PowerManager::current_thermal_status_available() => {
      let status = pm.current_thermal_status() catch { _ => 0 }
      if status >= @AndroidOs.PowerManager_THERMAL_STATUS_CRITICAL {
        @caps_power.ThermalState::Critical
      } else if status >= @AndroidOs.PowerManager_THERMAL_STATUS_SEVERE {
        @caps_power.ThermalState::Serious
      } else if status >= @AndroidOs.PowerManager_THERMAL_STATUS_LIGHT {
        @caps_power.ThermalState::Fair
      } else {
        @caps_power.ThermalState::Nominal
      }
    }
    _ => @caps_power.ThermalState::Nominal
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  if self.headless {
    return @caps_power.PowerDriver::set_keep_awake(self.mem, kind, enabled)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match kind {
    @caps_power.WakeLockKind::Display =>
      match self.activity {
        Some(act) => {
          let ok = act.set_keep_screen_on(enabled)
          if ok {
            self.display_keep_awake = enabled
          }
          ok
        }
        None => false
      }
    @caps_power.WakeLockKind::System =>
      if enabled {
        match self.system_wake_lock {
          Some(wl) => {
            if !wl.is_held() {
              wl.acquire()
            }
            true
          }
          None =>
            match self.power_manager() {
              Some(pm) =>
                match
                  pm.new_wake_lock(
                    @AndroidOs.PowerManager_PARTIAL_WAKE_LOCK,
                    "app:system",
                  ) {
                  Some(wl) => {
                    wl.acquire()
                    self.system_wake_lock = Some(wl)
                    true
                  }
                  None => false
                }
              None => false
            }
        }
      } else {
        match self.system_wake_lock {
          Some(wl) => {
            if wl.is_held() {
              wl.release()
            }
            true
          }
          None => false
        }
      }
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  if self.headless {
    return @caps_power.PowerDriver::is_keep_awake(self.mem, kind)
  }
  match kind {
    @caps_power.WakeLockKind::Display => self.display_keep_awake
    @caps_power.WakeLockKind::System =>
      match self.system_wake_lock {
        Some(wl) => wl.is_held()
        None => false
      }
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn network_status(
  self,
) {
  if self.headless {
    return @caps_power.PowerDriver::network_status(self.mem)
  }
  if @JniRuntime.is_android() {
    match resolve_android_context(self.context, self.activity) {
      Some(ctx) =>
        match
          ctx.get_system_service(@AndroidContent.Context_CONNECTIVITY_SERVICE) {
          Some(svc) => {
            let cm = @AndroidNet.ConnectivityManager::from_jobject(
              svc.as_jobject(),
            )
            let metered = cm.is_active_network_metered()
            match cm.active_network_info() {
              Some(info) if info.is_connected() => {
                let kind = match info.get_type() {
                  t if t == @AndroidNet.ConnectivityManager_TYPE_WIFI =>
                    @caps_power.NetworkKind::Wifi
                  t if t == @AndroidNet.ConnectivityManager_TYPE_MOBILE =>
                    @caps_power.NetworkKind::Cellular
                  t if t == @AndroidNet.ConnectivityManager_TYPE_ETHERNET =>
                    @caps_power.NetworkKind::Ethernet
                  _ => @caps_power.NetworkKind::Other
                }
                return { online: true, kind, metered, constrained: false, }
              }
              _ =>
                return {
                  online: false,
                  kind: @caps_power.NetworkKind::Offline,
                  metered: false,
                  constrained: false,
                }
            }
          }
          None => ()
        }
      None => ()
    }
  }
  @caps_power.NetworkStatus::new(
    online=false,
    kind=@caps_power.NetworkKind::Offline,
  )
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn on_network_change(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_network_change(self.mem, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  if self.headless {
    @caps_power.PowerDriver::on_lifecycle(self.mem, cb)
  }
}

///|
pub impl @caps_power.PowerDriver for AndroidPowerDriver with fn idle_seconds(
  self,
) {
  if self.headless {
    @caps_power.PowerDriver::idle_seconds(self.mem)
  } else {
    0.0
  }
}

// ============================================================================
// 6. AndroidBackgroundDriver (`@AndroidxWork.WorkManager`)
// ============================================================================

///|
