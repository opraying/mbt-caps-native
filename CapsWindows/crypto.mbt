///|
/// Platform implementation of `opraying/caps/Crypto` (WindowsCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit Windows `SubtleCrypto` (`BCryptGenRandom`), dialogs
/// (`Commdlg::GetOpenFileNameW` / `GetSaveFileNameW` / `Winuser::MessageBoxW`),
/// notifications (`Shellapi` / tracked state), and `DragAcceptFiles` /
/// `DragQueryFileW` drop path extraction over `opraying/win32` with zero `.c` glue.

///|
pub struct WindowsCryptoDriver {
  headless : Bool
  fallback : @caps_crypto.MemoryCryptoDriver
}

///|
pub fn WindowsCryptoDriver::new(
  headless~ : Bool = false,
) -> WindowsCryptoDriver {
  { headless, fallback: @caps_crypto.MemoryCryptoDriver::new(), }
}

///|
pub extend WindowsCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for WindowsCryptoDriver with fn fill_random(
  self,
  len,
) {
  if self.headless {
    return @caps_crypto.CryptoDriver::fill_random(self.fallback, len)
  }
  if !win_desktop_supported() {
    raise @caps_crypto.CryptoError::OperationError(
      "Windows BCryptGenRandom requires Windows runtime",
    )
  }
  @Bcrypt.random_bytes(len) catch {
    err =>
      raise @caps_crypto.CryptoError::OperationError(
        "BCryptGenRandom failed: \{err}",
      )
  }
}

///|
