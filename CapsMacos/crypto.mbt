///|
/// Platform implementation of `opraying/caps/Crypto` (MacosCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit macOS `SubtleCrypto` (`Security::SecRandomCopyBytes`), native
/// dialogs (`NSOpenPanel` / `NSSavePanel` / `NSAlert`), OS notifications
/// (`UNUserNotificationCenter::current_checked()`), and drag-and-drop file URL
/// registration over `opraying/objc2` with zero `.c`/`.m` glue.

///|
/// Hardware CSPRNG driver backed by `Security.framework` `SecRandomCopyBytes`.
pub struct MacosCryptoDriver {
  _unused : Unit
}

///|
pub fn MacosCryptoDriver::new() -> MacosCryptoDriver {
  { _unused: (), }
}

///|
pub extend MacosCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for MacosCryptoDriver with fn fill_random(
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
fn collect_filter_extensions(
  filters : Array[@caps_desktop_io.FileFilter],
) -> Array[String] {
  let out : Array[String] = []
  for f in filters {
    for ext in f.extensions {
      if ext != "" && ext != "*" {
        out.push(ext)
      }
    }
  }
  out
}

///|
/// Native macOS dialog driver backed by `NSOpenPanel`, `NSSavePanel`, and `NSAlert`.
