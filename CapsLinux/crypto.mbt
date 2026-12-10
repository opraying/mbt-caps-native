///|
/// Platform implementation of `opraying/caps/Crypto` (LinuxCryptoDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit Linux `SubtleCrypto` (`/dev/urandom` via `Gio::File` + `GLib`),
/// GTK4 `GtkFileDialog` / modal message dialog helpers, `libnotify` (`Notify`),
/// and GTK4 `DropTarget` wiring over `opraying/linux` (`0` `.c` glue).
/// Lives exclusively inside `linux/driver/caps` so `linux-shell-headless`
/// preserves strictly 5 system `DT_NEEDED`.

///|
pub struct LinuxCryptoDriver {
  headless : Bool
  fallback : @caps_crypto.MemoryCryptoDriver
}

///|
pub fn LinuxCryptoDriver::new(headless~ : Bool = false) -> LinuxCryptoDriver {
  { headless, fallback: @caps_crypto.MemoryCryptoDriver::new(), }
}

///|
pub extend LinuxCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for LinuxCryptoDriver with fn fill_random(
  self,
  len,
) {
  if len <= 0 {
    return b""
  }
  if self.headless {
    return @caps_crypto.CryptoDriver::fill_random(self.fallback, len)
  }
  try {
    let f = @Gio.File::new_for_path("/dev/urandom")
    let stream = f.read()
    defer ignore(stream.close())
    let out = stream.read_bytes(len.to_uint64())
    if out.length() == len {
      out
    } else {
      raise @caps_crypto.CryptoError::OperationError(
        "/dev/urandom short read: got \{out.length()} of \{len} bytes",
      )
    }
  } catch {
    @caps_crypto.CryptoError::OperationError(msg) =>
      raise @caps_crypto.CryptoError::OperationError(msg)
    err =>
      raise @caps_crypto.CryptoError::OperationError(
        "/dev/urandom read failed: \{err}",
      )
  }
}

///|
