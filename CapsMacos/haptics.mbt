///|
/// Platform implementation of `opraying/caps/Haptics` (MacosHapticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosHapticsDriver {
  headless : Bool
}

///|
pub fn MacosHapticsDriver::new(headless~ : Bool = false) -> MacosHapticsDriver {
  { headless, }
}

///|
pub impl @caps_haptics.HapticsDriver for MacosHapticsDriver with fn is_supported(
  self,
) {
  !self.headless
}

///|
pub impl @caps_haptics.HapticsDriver for MacosHapticsDriver with fn trigger(
  self,
  style,
) {
  if self.headless {
    return false
  }
  let name = match style {
    Selection => "alignment"
    Heavy | Warning | Error => "level"
    _ => "generic"
  }
  @AppKit.perform_haptic(name)
}

///|
/// macOS Share / NSWorkspace open driver (mailto + browser URLs; honest
/// `Unavailable` for SMS composer which does not exist natively on macOS).
