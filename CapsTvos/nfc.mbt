///|
/// Platform implementation of `opraying/caps/Nfc` (TvOsUnsupportedNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedNfcDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedNfcDriver::new() -> TvOsUnsupportedNfcDriver {
  { _pad: (), }
}

///|
pub impl @caps_nfc.NfcDriver for TvOsUnsupportedNfcDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for TvOsUnsupportedNfcDriver with fn start_session(
  _self,
  _msg,
  _cb,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for TvOsUnsupportedNfcDriver with fn stop_session(
  _self,
) {
  ()
}

///|
pub impl @caps_nfc.NfcDriver for TvOsUnsupportedNfcDriver with fn write_ndef(
  _self,
  _uid,
  _records,
  on_result,
) {
  on_result(Err("tvOS does not include CoreNFC"))
}

///|
pub impl @caps_nfc.NfcDriver for TvOsUnsupportedNfcDriver with fn transceive_apdu(
  _self,
  _uid,
  _apdu,
  on_result,
) {
  on_result(Err("tvOS does not include CoreNFC"))
}

///|
