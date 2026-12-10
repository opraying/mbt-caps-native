///|
/// Platform implementation of `opraying/caps/Crypto` (IosCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit iOS `SubtleCrypto` (`Security::SecRandomCopyBytes`) and
/// `UNUserNotificationCenter::current_checked()` notification driver.

///|
pub struct IosCryptoDriver {
  _unused : Unit
}

///|
pub fn IosCryptoDriver::new() -> IosCryptoDriver {
  { _unused: (), }
}

///|
pub extend IosCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for IosCryptoDriver with fn fill_random(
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
