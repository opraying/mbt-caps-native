///|
/// Platform implementation of `opraying/caps/Device` (WatchOsDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ============================================================================
// 1. Device (`WatchKit` `WKInterfaceDevice` + Watch Form Factor / AOD / Crown)
// ============================================================================

///|
/// Native watchOS device driver reporting `DeviceFormFactor::Watch`, querying
/// `WKInterfaceDevice.currentDevice()` when WatchKit is loaded, and managing
/// Always-On Display ambient state & Digital Crown listeners.
pub struct WatchOsDeviceDriver {
  mut ambient : @caps_device.AmbientDisplayState
  safe_insets : @caps_device.SafeAreaInsets
  mut next_listener_id : Int32
  crown_listeners : Map[Int32, (@caps_device.RotaryCrownEvent) -> Unit]
  ambient_listeners : Map[Int32, (@caps_device.AmbientDisplayState) -> Unit]
  mut last_haptic_type : Int64?
}

///|
pub fn WatchOsDeviceDriver::new() -> WatchOsDeviceDriver {
  {
    ambient: @caps_device.AmbientDisplayState::inactive(),
    safe_insets: @caps_device.SafeAreaInsets::new(
      top=8.0,
      right=4.0,
      bottom=8.0,
      left=4.0,
      is_round_display=false,
    ),
    next_listener_id: 1,
    crown_listeners: Map([]),
    ambient_listeners: Map([]),
    last_haptic_type: None,
  }
}

///|
/// Queries `WKInterfaceDevice.currentDevice().screenBounds` and `screenScale`
/// when WatchKit is loaded; returns default Apple Watch 45mm metrics on host.
pub fn WatchOsDeviceDriver::screen_metrics(
  _self : WatchOsDeviceDriver,
) -> (Double, Double, Double) {
  if is_watchkit_available() {
    let dev = @WatchKit.WKInterfaceDevice::current_device()
    let b = dev.screen_bounds()
    let sc = dev.screen_scale()
    (
      if b.size.width > 0.0 {
        b.size.width
      } else {
        198.0
      },
      if b.size.height > 0.0 {
        b.size.height
      } else {
        242.0
      },
      if sc > 0.0 {
        sc
      } else {
        2.0
      },
    )
  } else {
    (198.0, 242.0, 2.0)
  }
}

///|
/// Queries `WKInterfaceDevice.currentDevice().wristLocation` (`"left"`,
/// `"right"`, or `"unknown"` when WatchKit is absent).
pub fn WatchOsDeviceDriver::wrist_location(
  _self : WatchOsDeviceDriver,
) -> String {
  if !is_watchkit_available() {
    return "unknown"
  }
  let loc = @Objc2Runtime.enum_to_i64(
    @WatchKit.WKInterfaceDevice::current_device().wrist_location(),
  )
  if loc == @WatchKit.WKInterfaceDeviceWristLocationLeft {
    "left"
  } else if loc == @WatchKit.WKInterfaceDeviceWristLocationRight {
    "right"
  } else {
    "unknown"
  }
}

///|
/// Queries `WKInterfaceDevice.currentDevice().crownOrientation` (`"left"`,
/// `"right"`, or `"unknown"` when WatchKit is absent).
pub fn WatchOsDeviceDriver::crown_orientation(
  _self : WatchOsDeviceDriver,
) -> String {
  if !is_watchkit_available() {
    return "unknown"
  }
  let ori = @Objc2Runtime.enum_to_i64(
    @WatchKit.WKInterfaceDevice::current_device().crown_orientation(),
  )
  if ori == @WatchKit.WKInterfaceDeviceCrownOrientationLeft {
    "left"
  } else if ori == @WatchKit.WKInterfaceDeviceCrownOrientationRight {
    "right"
  } else {
    "unknown"
  }
}

///|
/// Plays a WatchKit haptic cue via `WKInterfaceDevice.currentDevice().playHaptic:`.
/// Returns `false` honestly when WatchKit is absent.
pub fn WatchOsDeviceDriver::play_haptic(
  self : WatchOsDeviceDriver,
  haptic_type : Int64,
) -> Bool {
  self.last_haptic_type = Some(haptic_type)
  if !is_watchkit_available() {
    return false
  }
  @WatchKit.WKInterfaceDevice::current_device().play_haptic(
    @Objc2Runtime.enum_from_i64(haptic_type),
  )
  true
}

///|
/// Updates Always-On Display ambient state and notifies registered listeners.
pub fn WatchOsDeviceDriver::set_ambient_state(
  self : WatchOsDeviceDriver,
  state : @caps_device.AmbientDisplayState,
) -> Unit {
  self.ambient = state
  self.ambient_listeners.each(fn(_id, cb) { cb(state) })
}

///|
/// Dispatches a Digital Crown rotary event to registered listeners.
pub fn WatchOsDeviceDriver::emit_rotary_crown(
  self : WatchOsDeviceDriver,
  ev : @caps_device.RotaryCrownEvent,
) -> Unit {
  self.crown_listeners.each(fn(_id, cb) { cb(ev) })
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn form_factor(
  _self,
) {
  @caps_device.DeviceFormFactor::Watch
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn safe_area_insets(
  self,
) {
  self.safe_insets
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn ambient_state(
  self,
) {
  self.ambient
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn on_rotary_crown(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.crown_listeners.set(id, cb)
  id
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn off_rotary_crown(
  self,
  id,
) {
  ignore(self.crown_listeners.remove(id))
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn on_ambient_change(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.ambient_listeners.set(id, cb)
  id
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn off_ambient_change(
  self,
  id,
) {
  ignore(self.ambient_listeners.remove(id))
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn supports_alternate_icons(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn set_app_icon(
  _self,
  _name,
) {
  Err("alternate app icons are unsupported on watchOS")
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn brightness(
  _self,
) {
  -1.0
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn set_brightness(
  _self,
  _value,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn capture_screen_png(
  _self,
  _target,
) {
  Err("programmatic screen capture is unsupported on watchOS")
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn set_pointer_lock(
  _self,
  _locked,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn open_app_settings(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn install_provenance(
  _self,
) {
  let bundle = @Foundation.NSBundle::main_bundle()
  let receipt = match bundle.app_store_receipt_url() {
    Some(u) => u.path_str()
    None => None
  }
  let source = match receipt {
    Some(p) =>
      if p.has_suffix("sandboxReceipt") {
        @caps_device.InstallSourceKind::TestFlight
      } else {
        @caps_device.InstallSourceKind::AppStore
      }
    None => @caps_device.InstallSourceKind::Development
  }
  @caps_device.InstallProvenance::new(
    source~,
    installer_package=bundle.bundle_identifier(),
  )
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn disk_space(
  _self,
) {
  let total = watchos_volume_value(
    "/",
    @Foundation.nsurl_volume_total_capacity_key(),
  ).unwrap_or(0L)
  let available = watchos_volume_value(
    "/",
    @Foundation.nsurl_volume_available_capacity_for_important_usage_key(),
  ).unwrap_or(0L)
  let opportunistic = watchos_volume_value(
    "/",
    @Foundation.nsurl_volume_available_capacity_for_opportunistic_usage_key(),
  ).unwrap_or(available)
  @caps_device.DiskSpaceInfo::new(
    total_bytes=total,
    available_bytes=available,
    opportunistic_bytes=opportunistic,
  )
}

///|
pub impl @caps_device.DeviceDriver for WatchOsDeviceDriver with fn device_identity(
  _self,
) {
  if is_watchkit_available() {
    let dev = @WatchKit.WKInterfaceDevice::current_device()
    @caps_device.DeviceIdentity::new(
      device_name=dev.name(),
      device_model=dev.model(),
      os_version="watchOS \{dev.system_version()}",
    )
  } else {
    let ver = @Foundation.NSProcessInfo::process_info().operating_system_version_string()
    @caps_device.DeviceIdentity::new(
      device_name=@Darwin.host_name().unwrap_or("Apple Watch"),
      device_model="Apple Watch (host)",
      os_version=ver,
    )
  }
}

// ============================================================================
// 2. Haptics (`WKInterfaceDevice.playHaptic:`)
// ============================================================================

///|
