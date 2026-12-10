///|
/// Platform implementation of `opraying/caps/Nfc` (WindowsNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsNfcDriver {
  priv headless : Bool
  priv fallback : @caps_nfc.MemoryNfcDriver
}

///|
/// Create a new `WindowsNfcDriver`.
pub fn WindowsNfcDriver::new(headless~ : Bool = false) -> WindowsNfcDriver {
  { headless, fallback: @caps_nfc.MemoryNfcDriver::new(), }
}

///|
/// Access the underlying `MemoryNfcDriver` for test simulation.
pub fn WindowsNfcDriver::fallback(
  self : WindowsNfcDriver,
) -> @caps_nfc.MemoryNfcDriver {
  self.fallback
}

///|
pub impl @caps_nfc.NfcDriver for WindowsNfcDriver with fn is_available(self) {
  if self.headless {
    @caps_nfc.NfcDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_nfc.NfcDriver for WindowsNfcDriver with fn start_session(
  self,
  alert,
  on_tag,
) {
  if self.headless {
    @caps_nfc.NfcDriver::start_session(self.fallback, alert, on_tag)
  } else {
    false
  }
}

///|
pub impl @caps_nfc.NfcDriver for WindowsNfcDriver with fn stop_session(self) {
  if self.headless {
    @caps_nfc.NfcDriver::stop_session(self.fallback)
  }
}

///|
pub impl @caps_nfc.NfcDriver for WindowsNfcDriver with fn write_ndef(
  self,
  uid,
  records,
  cb,
) {
  if self.headless {
    @caps_nfc.NfcDriver::write_ndef(self.fallback, uid, records, cb)
  } else {
    cb(Err("Windows NFC/PC-SC driver is not yet bound"))
  }
}

///|
pub impl @caps_nfc.NfcDriver for WindowsNfcDriver with fn transceive_apdu(
  self,
  uid,
  apdu,
  cb,
) {
  if self.headless {
    @caps_nfc.NfcDriver::transceive_apdu(self.fallback, uid, apdu, cb)
  } else {
    cb(Err("Windows NFC/PC-SC driver is not yet bound"))
  }
}

// ---------------------------------------------------------------------------
// 6. WindowsBackgroundDriver
// ---------------------------------------------------------------------------

///|
/// Windows background task driver keeping the system awake via
/// `@Winbase.thread_execution_state` while active tasks are running.
