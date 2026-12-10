///|
/// Platform implementation of `opraying/caps/Biometrics` (WatchOsBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsBiometricsDriver {
  keychain_service : String
}

///|
pub fn WatchOsBiometricsDriver::new(
  keychain_service~ : String = "holt.watchos.secrets",
) -> WatchOsBiometricsDriver {
  { keychain_service, }
}

///|
pub impl @caps_biometrics.BiometricDriver for WatchOsBiometricsDriver with fn availability(
  _self,
) {
  @caps_biometrics.BiometricStatus::Unavailable(
    "watchOS does not support Face ID or Touch ID biometrics",
  )
}

///|
pub impl @caps_biometrics.BiometricDriver for WatchOsBiometricsDriver with fn authenticate(
  _self,
  _reason,
) {
  @caps_biometrics.BiometricAuthResult::Failed(
    "biometrics unavailable on watchOS",
  )
}

///|
pub impl @caps_biometrics.BiometricDriver for WatchOsBiometricsDriver with fn put_protected_secret(
  self,
  key,
  value,
  _policy,
) {
  try {
    @Security.keychain_set(self.keychain_service, key, @utf8.encode(value))
    Ok(())
  } catch {
    err => Err("watchOS Keychain set failed: \{err}")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WatchOsBiometricsDriver with fn get_protected_secret(
  self,
  key,
  _reason,
) {
  try {
    match @Security.keychain_get(self.keychain_service, key) {
      Some(b) =>
        @caps_biometrics.ProtectedSecretResult::Value(@utf8.decode_lossy(b[:]))
      None => @caps_biometrics.ProtectedSecretResult::NotFound
    }
  } catch {
    err => @caps_biometrics.ProtectedSecretResult::Unavailable("\{err}")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for WatchOsBiometricsDriver with fn delete_protected_secret(
  self,
  key,
) {
  @Security.keychain_delete(self.keychain_service, key) catch {
    _ => false
  }
}

// ============================================================================
// 13. Compliance (`DeviceCheck` + honest ATT `NotApplicable` on watchOS)
// ============================================================================

///|
