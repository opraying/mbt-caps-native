///|
/// Platform implementation of `opraying/caps/Nfc` (WatchOsUnsupportedNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedNfcDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedNfcDriver::new() -> WatchOsUnsupportedNfcDriver {
  { _unused: (), }
}

///|
pub impl @caps_nfc.NfcDriver for WatchOsUnsupportedNfcDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for WatchOsUnsupportedNfcDriver with fn start_session(
  _self,
  _alert_msg,
  _on_tag,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for WatchOsUnsupportedNfcDriver with fn stop_session(
  _self,
) {
  ()
}

///|
pub impl @caps_nfc.NfcDriver for WatchOsUnsupportedNfcDriver with fn write_ndef(
  _self,
  _uid,
  _records,
  on_result,
) {
  on_result(Err("CoreNFC tag reading/writing is unavailable on watchOS"))
}

///|
pub impl @caps_nfc.NfcDriver for WatchOsUnsupportedNfcDriver with fn transceive_apdu(
  _self,
  _uid,
  _apdu,
  on_result,
) {
  on_result(Err("CoreNFC APDU transceive is unavailable on watchOS"))
}

///|
