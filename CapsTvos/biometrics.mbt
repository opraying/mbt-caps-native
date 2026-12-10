///|
/// Platform implementation of `opraying/caps/Biometrics` (TvOsBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsBiometricsDriver {
  priv headless : Bool
  priv service : String
  priv headless_kv : Map[String, String]
}

///|
pub fn TvOsBiometricsDriver::new(
  headless~ : Bool = false,
  service~ : String = "dev.holt.tvos.keychain",
) -> TvOsBiometricsDriver {
  { headless, service, headless_kv: Map([]), }
}

///|
/// Non-biometric tvOS `Security` Keychain get.
pub fn TvOsBiometricsDriver::keychain_get(
  self : TvOsBiometricsDriver,
  key : String,
) -> Result[String?, String] {
  if self.headless {
    return Ok(self.headless_kv.get(key))
  }
  try {
    match @Security.keychain_get(self.service, key) {
      Some(b) => Ok(Some(@utf8.decode_lossy(b[:])))
      None => Ok(None)
    }
  } catch {
    err => Err("Security Keychain read failed: \{err}")
  }
}

///|
/// Non-biometric tvOS `Security` Keychain set.
pub fn TvOsBiometricsDriver::keychain_set(
  self : TvOsBiometricsDriver,
  key : String,
  value : String,
) -> Result[Unit, String] {
  if self.headless {
    self.headless_kv.set(key, value)
    return Ok(())
  }
  try {
    @Security.keychain_set(self.service, key, @utf8.encode(value))
    Ok(())
  } catch {
    err => Err("Security Keychain write failed: \{err}")
  }
}

///|
/// Non-biometric tvOS `Security` Keychain delete.
pub fn TvOsBiometricsDriver::keychain_delete(
  self : TvOsBiometricsDriver,
  key : String,
) -> Result[Bool, String] {
  if self.headless {
    let had = self.headless_kv.contains(key)
    ignore(self.headless_kv.remove(key))
    return Ok(had)
  }
  Ok(@Security.keychain_delete(self.service, key)) catch {
    err => Err("Security Keychain delete failed: \{err}")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for TvOsBiometricsDriver with fn availability(
  _self,
) {
  @caps_biometrics.BiometricStatus::Unavailable(TVOS_NO_BIOMETRICS_MSG)
}

///|
pub impl @caps_biometrics.BiometricDriver for TvOsBiometricsDriver with fn authenticate(
  _self,
  _reason,
) {
  @caps_biometrics.BiometricAuthResult::Failed(TVOS_NO_BIOMETRICS_MSG)
}

///|
pub impl @caps_biometrics.BiometricDriver for TvOsBiometricsDriver with fn put_protected_secret(
  _self,
  _key,
  _value,
  _policy,
) {
  Err(TVOS_NO_BIOMETRICS_MSG)
}

///|
pub impl @caps_biometrics.BiometricDriver for TvOsBiometricsDriver with fn get_protected_secret(
  _self,
  _key,
  _reason,
) {
  @caps_biometrics.ProtectedSecretResult::Unavailable(TVOS_NO_BIOMETRICS_MSG)
}

///|
pub impl @caps_biometrics.BiometricDriver for TvOsBiometricsDriver with fn delete_protected_secret(
  _self,
  _key,
) {
  false
}

// ============================================================================
// 13. TvOsPowerDriver, TvOsCloudSyncDriver, TvOsPermissionDriver, TvOsDiagnosticsDriver
// ============================================================================

///|
