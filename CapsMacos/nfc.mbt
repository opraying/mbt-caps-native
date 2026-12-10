///|
/// Platform implementation of `opraying/caps/Nfc` (MacosNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosNfcDriver {
  headless : Bool
  fallback : &@caps_nfc.NfcDriver
}

///|
pub fn MacosNfcDriver::new(headless~ : Bool = false) -> MacosNfcDriver {
  { headless, fallback: @caps_nfc.MemoryNfcDriver::new(available=headless), }
}

///|
pub impl @caps_nfc.NfcDriver for MacosNfcDriver with fn is_available(self) {
  if self.headless {
    return self.fallback.is_available()
  }
  false
}

///|
pub impl @caps_nfc.NfcDriver for MacosNfcDriver with fn start_session(
  self,
  msg,
  cb,
) {
  if self.headless {
    return self.fallback.start_session(msg, cb)
  }
  false
}

///|
pub impl @caps_nfc.NfcDriver for MacosNfcDriver with fn stop_session(self) {
  if self.headless {
    self.fallback.stop_session()
  }
}

///|
pub impl @caps_nfc.NfcDriver for MacosNfcDriver with fn write_ndef(
  self,
  uid,
  records,
  on_result,
) {
  if self.headless {
    self.fallback.write_ndef(uid, records, on_result)
    return
  }
  on_result(Err("nfc unavailable on macOS"))
}

///|
pub impl @caps_nfc.NfcDriver for MacosNfcDriver with fn transceive_apdu(
  self,
  uid,
  apdu,
  on_result,
) {
  if self.headless {
    self.fallback.transceive_apdu(uid, apdu, on_result)
    return
  }
  on_result(Err("nfc unavailable on macOS"))
}

// ============================================================================
// 5. Power (`NSProcessInfo` thermal/low-power/activity + `CoreGraphics` idle)
// ============================================================================

///|
