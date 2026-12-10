///|
/// Platform implementation of `opraying/caps/Crypto` (AndroidCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit Android `SubtleCrypto` (`java.security.SecureRandom`) and
/// `NotificationHost` driver over `opraying/jni`. Falls back cleanly when `!@JniRuntime.is_android()`
/// so host unit tests run without a JVM.

///|
pub struct AndroidCryptoDriver {
  headless : Bool
  fallback : @caps_crypto.MemoryCryptoDriver
}

///|
pub fn AndroidCryptoDriver::new(
  headless~ : Bool = false,
) -> AndroidCryptoDriver {
  { headless, fallback: @caps_crypto.MemoryCryptoDriver::new(), }
}

///|
pub extend AndroidCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for AndroidCryptoDriver with fn fill_random(
  self,
  len,
) {
  if self.headless {
    return @caps_crypto.CryptoDriver::fill_random(self.fallback, len)
  }
  if !@JniRuntime.is_android() {
    raise @caps_crypto.CryptoError::OperationError(
      "Android SecureRandom requires Android JNI runtime",
    )
  }
  if len <= 0 {
    return b""
  }
  try {
    let rng = @JavaSecurity.SecureRandom::new()
    let arr = match @JniRuntime.JByteArray::make(len) {
      Some(a) => a
      None => raise @JniRuntime.Missing
    }
    rng.next_bytes(arr)
    @JniRuntime.check_jni()
    arr.to_bytes_checked()
  } catch {
    err =>
      raise @caps_crypto.CryptoError::OperationError(
        "SecureRandom.nextBytes failed: \{err}",
      )
  }
}

///|
