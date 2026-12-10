///|
/// Platform implementation of `opraying/caps/Haptics` (WatchOsHapticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsHapticsDriver {
  mut last_haptic_type : Int64?
}

///|
pub fn WatchOsHapticsDriver::new() -> WatchOsHapticsDriver {
  { last_haptic_type: None, }
}

///|
pub fn WatchOsHapticsDriver::last_haptic_type(
  self : WatchOsHapticsDriver,
) -> Int64? {
  self.last_haptic_type
}

///|
fn watchos_haptic_code(style : @caps_haptics.HapticStyle) -> Int64 {
  match style {
    Light => @WatchKit.WKHapticTypeClick
    Medium => @WatchKit.WKHapticTypeDirectionUp
    Heavy => @WatchKit.WKHapticTypeNotification
    Selection => @WatchKit.WKHapticTypeClick
    Success => @WatchKit.WKHapticTypeSuccess
    Warning => @WatchKit.WKHapticTypeRetry
    Error => @WatchKit.WKHapticTypeFailure
  }
}

///|
pub impl @caps_haptics.HapticsDriver for WatchOsHapticsDriver with fn is_supported(
  _self,
) {
  is_watchkit_available()
}

///|
pub impl @caps_haptics.HapticsDriver for WatchOsHapticsDriver with fn trigger(
  self,
  style,
) {
  let code = watchos_haptic_code(style)
  self.last_haptic_type = Some(code)
  if !is_watchkit_available() {
    return false
  }
  @WatchKit.WKInterfaceDevice::current_device().play_haptic(
    @Objc2Runtime.enum_from_i64(code),
  )
  true
}

// ============================================================================
// 3. Power (`WKInterfaceDevice` Battery + `WKExtendedRuntimeSession`)
// ============================================================================

///|
