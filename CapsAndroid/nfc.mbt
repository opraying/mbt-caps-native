///|
/// Platform implementation of `opraying/caps/Nfc` (AndroidNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidNfcDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_nfc.MemoryNfcDriver
}

///|
pub fn AndroidNfcDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidNfcDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_nfc.MemoryNfcDriver::new(available=true),
  }
}

///|
pub fn AndroidNfcDriver::simulate_tag_detected(
  self : AndroidNfcDriver,
  tag : @caps_nfc.NfcTag,
) -> Bool {
  self.mem.simulate_tag_detected(tag)
}

///|
/// Builds a native Android `NdefMessage` from portable `NdefRecordKind` values
/// using `opraying/jni@0.1.11` `@AndroidNfc` overlays (`make_uri_ndef_record`,
/// `make_text_ndef_record`, `make_ndef_message`, or raw `NdefMessage::new`).
pub fn build_android_ndef_message(
  records : Array[@caps_nfc.NdefRecordKind],
) -> @AndroidNfc.NdefMessage raise @JniRuntime.JniError {
  if !@JniRuntime.is_android() {
    raise @JniRuntime.JniError::unavailable()
  }
  let mut simple_only = true
  for r in records {
    match r {
      @caps_nfc.NdefRecordKind::Uri(_) | @caps_nfc.NdefRecordKind::Text(_, _) =>
        ()
      _ => simple_only = false
    }
  }
  if simple_only && records.length() > 0 {
    let jrecords : Array[@AndroidNfc.NdefRecord] = []
    for r in records {
      match r {
        @caps_nfc.NdefRecordKind::Uri(u) =>
          jrecords.push(@AndroidNfc.make_uri_ndef_record(u))
        @caps_nfc.NdefRecordKind::Text(lang, txt) =>
          jrecords.push(@AndroidNfc.make_text_ndef_record(lang, txt))
        _ => ()
      }
    }
    @AndroidNfc.make_ndef_message(jrecords[:])
  } else {
    let raw = @caps_nfc.encode_ndef_message(records)
    let jbytes = @JniRuntime.JByteArray::of_bytes(raw[:])
    @AndroidNfc.NdefMessage::new(jbytes)
  }
}

///|
pub impl @caps_nfc.NfcDriver for AndroidNfcDriver with fn is_available(self) {
  if self.headless {
    return @caps_nfc.NfcDriver::is_available(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) =>
      @AndroidNfc.is_nfc_supported(ctx) && @AndroidNfc.is_nfc_enabled(ctx)
    None => false
  }
}

///|
pub impl @caps_nfc.NfcDriver for AndroidNfcDriver with fn start_session(
  self,
  alert_message,
  on_tag,
) {
  if self.headless {
    return @caps_nfc.NfcDriver::start_session(self.mem, alert_message, on_tag)
  }
  false
}

///|
pub impl @caps_nfc.NfcDriver for AndroidNfcDriver with fn stop_session(self) {
  if self.headless {
    @caps_nfc.NfcDriver::stop_session(self.mem)
    return
  }
  if @JniRuntime.is_android() {
    match
      (resolve_android_context(self.context, self.activity), self.activity) {
      (Some(ctx), Some(act)) =>
        match @AndroidNfc.NfcAdapter::get_default_adapter(ctx) {
          Some(adapter) => adapter.disable_reader_mode(act.as_jobject())
          None => ()
        }
      _ => ()
    }
  }
}

///|
pub impl @caps_nfc.NfcDriver for AndroidNfcDriver with fn write_ndef(
  self,
  uid_hex,
  records,
  on_result,
) {
  if self.headless {
    @caps_nfc.NfcDriver::write_ndef(self.mem, uid_hex, records, on_result)
  } else {
    on_result(Err("Android NFC NDEF tag writing is not yet bound"))
  }
}

///|
pub impl @caps_nfc.NfcDriver for AndroidNfcDriver with fn transceive_apdu(
  self,
  uid_hex,
  apdu,
  on_result,
) {
  if self.headless {
    @caps_nfc.NfcDriver::transceive_apdu(self.mem, uid_hex, apdu, on_result)
  } else {
    on_result(Err("Android NFC IsoDep APDU transceive is not yet bound"))
  }
}

// ============================================================================
// 5. AndroidPowerDriver (`BatteryManager` + `PowerManager` + `ConnectivityManager`)
// ============================================================================

///|
