///|
/// Platform implementation of `opraying/caps/Biometrics` (WindowsBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsBiometricsDriver {
  headless : Bool
}

///|
pub fn WindowsBiometricsDriver::new(
  headless~ : Bool = false,
) -> WindowsBiometricsDriver {
  { headless, }
}

///|
pub impl @caps_biometrics.BiometricDriver for WindowsBiometricsDriver with fn availability(
  self,
) {
  if self.headless {
    return @caps_biometrics.BiometricStatus::Available(WindowsHello)
  }
  @caps_biometrics.BiometricStatus::Unavailable(
    "Windows Hello WinBioVerify / UserConsentVerifier binding unavailable",
  )
}

///|
pub impl @caps_biometrics.BiometricDriver for WindowsBiometricsDriver with fn authenticate(
  self,
  _reason,
) {
  if self.headless {
    return @caps_biometrics.BiometricAuthResult::Authenticated
  }
  @caps_biometrics.BiometricAuthResult::Failed(
    "Windows Hello biometric verification binding unavailable",
  )
}

///|
/// Windows Camera / Share / Process / NetProxy / Discovery / Permissions drivers.
