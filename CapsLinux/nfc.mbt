///|
/// Platform implementation of `opraying/caps/Nfc` (LinuxNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxNfcDriver {
  priv headless : Bool
  priv fallback : @caps_nfc.MemoryNfcDriver
}

///|
/// Create a new `LinuxNfcDriver`.
pub fn LinuxNfcDriver::new(headless~ : Bool = false) -> LinuxNfcDriver {
  { headless, fallback: @caps_nfc.MemoryNfcDriver::new(available=false), }
}

///|
/// Access the underlying `MemoryNfcDriver` for test simulation.
pub fn LinuxNfcDriver::fallback(
  self : LinuxNfcDriver,
) -> @caps_nfc.MemoryNfcDriver {
  self.fallback
}

///|
pub impl @caps_nfc.NfcDriver for LinuxNfcDriver with fn is_available(self) {
  if self.headless {
    @caps_nfc.NfcDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_nfc.NfcDriver for LinuxNfcDriver with fn start_session(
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
pub impl @caps_nfc.NfcDriver for LinuxNfcDriver with fn stop_session(self) {
  if self.headless {
    @caps_nfc.NfcDriver::stop_session(self.fallback)
  }
}

///|
pub impl @caps_nfc.NfcDriver for LinuxNfcDriver with fn write_ndef(
  self,
  uid,
  records,
  cb,
) {
  if self.headless {
    @caps_nfc.NfcDriver::write_ndef(self.fallback, uid, records, cb)
  } else {
    cb(Err("Linux NFC neard/PC-SC driver is not yet bound"))
  }
}

///|
pub impl @caps_nfc.NfcDriver for LinuxNfcDriver with fn transceive_apdu(
  self,
  uid,
  apdu,
  cb,
) {
  if self.headless {
    @caps_nfc.NfcDriver::transceive_apdu(self.fallback, uid, apdu, cb)
  } else {
    cb(Err("Linux NFC neard/PC-SC driver is not yet bound"))
  }
}

// ---------------------------------------------------------------------------
// 6. LinuxBackgroundDriver
// ---------------------------------------------------------------------------

///|
/// Linux background task driver backed by XDG Desktop Portal Background
/// options (`@Portal.build_background_options`) and `MemoryBackgroundDriver` fallback.
