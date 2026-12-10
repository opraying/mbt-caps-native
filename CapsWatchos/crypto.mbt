///|
/// Platform implementation of `opraying/caps/Crypto` (WatchOsCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsCryptoDriver {
  _unused : Unit
}

///|
pub fn WatchOsCryptoDriver::new() -> WatchOsCryptoDriver {
  { _unused: (), }
}

///|
pub impl @caps_crypto.CryptoDriver for WatchOsCryptoDriver with fn fill_random(
  _self,
  len,
) {
  match @Security.sec_random_bytes(len) {
    Ok(b) => b
    Err(code) =>
      raise @caps_crypto.CryptoError::OperationError(
        "SecRandomCopyBytes failed with OSStatus \{code}",
      )
  }
}

///|
