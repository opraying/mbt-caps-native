///|
/// Platform implementation of `opraying/caps/Biometrics` (LinuxBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxBiometricsDriver {
  priv _unused : Int32
}

///|
pub fn LinuxBiometricsDriver::new() -> LinuxBiometricsDriver {
  { _unused: 0, }
}

///|
pub impl @caps_biometrics.BiometricDriver for LinuxBiometricsDriver with fn availability(
  _self,
) {
  @caps_biometrics.BiometricStatus::Unavailable("fprintd not attached")
}

///|
pub impl @caps_biometrics.BiometricDriver for LinuxBiometricsDriver with fn authenticate(
  _self,
  _reason,
) {
  @caps_biometrics.BiometricAuthResult::Failed("fprintd not attached")
}

///|
