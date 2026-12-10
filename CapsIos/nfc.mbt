///|
/// Platform implementation of `opraying/caps/Nfc` (IosNfcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosNfcDriver {
  headless : Bool
  fallback : &@caps_nfc.NfcDriver
  mut session : @CoreNFC.NFCNDEFReaderSession?
  mut delegate : @CoreNFC.NFCNDEFReaderSessionDelegate?
}

///|
pub fn IosNfcDriver::new(headless~ : Bool = false) -> IosNfcDriver {
  {
    headless,
    fallback: @caps_nfc.MemoryNfcDriver::new(),
    session: None,
    delegate: None,
  }
}

///|
fn IosNfcDriver::is_corenfc_ready(self : IosNfcDriver) -> Bool {
  ios_native_active(self.headless) &&
  !(@CoreNFC.NFCNDEFReaderSession::static_class() is None)
}

///|
pub impl @caps_nfc.NfcDriver for IosNfcDriver with fn is_available(self) {
  if self.headless {
    return self.fallback.is_available()
  }
  if !self.is_corenfc_ready() {
    return false
  }
  @CoreNFC.NFCNDEFReaderSession::reading_available()
}

///|
pub impl @caps_nfc.NfcDriver for IosNfcDriver with fn start_session(
  self,
  alert_message,
  on_tag,
) {
  if self.headless {
    return self.fallback.start_session(alert_message, on_tag)
  }
  if !self.is_corenfc_ready() {
    return false
  }
  if !@CoreNFC.NFCNDEFReaderSession::reading_available() {
    return false
  }
  let decl = @Objc2Runtime.ClassDecl::new(
    ios_next_eco_class_name("CapsIosNfcDelegate"),
  ).conform("NFCNDEFReaderSessionDelegate")
  let decl = @CoreNFC.NFCNDEFReaderSessionDelegate::on_did_detect_ndefs(decl, fn(
    _self,
    _sess,
    messages,
  ) {
    let records : Array[@caps_nfc.NdefRecordKind] = []
    let count = messages.count()
    for i = 0UL; i < count; i = i + 1UL {
      let msg = @CoreNFC.NFCNDEFMessage::from_object(
        messages.object_at_index(i).as_object(),
      )
      for rec in msg.records().iter() {
        let payload_bytes = rec.payload().to_bytes()
        records.push(
          @caps_nfc.NdefRecordKind::Mime(
            "application/octet-stream", payload_bytes,
          ),
        )
      }
    }
    on_tag({
      uid_hex: "ios-ndef",
      techs: ["NDEF"],
      records,
      writable: false,
      max_bytes: 0,
    })
  })
  let decl = @CoreNFC.NFCNDEFReaderSessionDelegate::on_did_invalidate_with_error(
    decl,
    fn(_self, _sess, _err) { self.session = None },
  )
  let del = match decl.instance() {
    Some(obj) => @CoreNFC.NFCNDEFReaderSessionDelegate::from_object(obj)
    None => return false
  }
  let sess = @CoreNFC.NFCNDEFReaderSession::new_with_delegate(
    del,
    queue=Some(@Dispatch.DispatchQueue::main()),
    invalidate_after_first_read=true,
  )
  if alert_message != "" {
    sess.as_nfcreadersession().set_alert_message(alert_message)
  }
  self.delegate = Some(del)
  self.session = Some(sess)
  sess.as_nfcreadersession().begin_session()
  true
}

///|
pub impl @caps_nfc.NfcDriver for IosNfcDriver with fn stop_session(self) {
  if self.headless {
    self.fallback.stop_session()
    return
  }
  if !self.is_corenfc_ready() {
    return
  }
  match self.session {
    Some(s) => {
      s.as_nfcreadersession().invalidate_session()
      self.session = None
    }
    None => ()
  }
}

///|
pub impl @caps_nfc.NfcDriver for IosNfcDriver with fn write_ndef(
  self,
  uid,
  records,
  on_result,
) {
  if self.headless {
    self.fallback.write_ndef(uid, records, on_result)
  } else {
    on_result(Err("iOS CoreNFC NDEF tag writing is not yet bound"))
  }
}

///|
pub impl @caps_nfc.NfcDriver for IosNfcDriver with fn transceive_apdu(
  self,
  uid,
  apdu,
  on_result,
) {
  if self.headless {
    self.fallback.transceive_apdu(uid, apdu, on_result)
  } else {
    on_result(Err("iOS CoreNFC ISO-7816 APDU transceive is not yet bound"))
  }
}

// ============================================================================
// 5. Power (`UIDevice` battery + `UIApplication` idle timer + `NSProcessInfo`)
// ============================================================================

///|
