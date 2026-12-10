///|
/// Platform implementation of `opraying/caps/Compliance` (WatchOsComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsComplianceDriver {
  mut cached_key_id : String?
}

///|
pub fn WatchOsComplianceDriver::new() -> WatchOsComplianceDriver {
  { cached_key_id: None, }
}

///|
pub impl @caps_compliance.ComplianceDriver for WatchOsComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  if @DeviceCheck.DCAppAttestService::static_class() is None {
    return Err("DeviceCheck DCAppAttestService unavailable")
  }
  let service = @DeviceCheck.DCAppAttestService::shared_service()
  if !service.is_supported() {
    return Err(
      "DCAppAttestService unsupported on this watchOS host or unsigned build",
    )
  }
  let key_id = match self.cached_key_id {
    Some(k) => k
    None => {
      let done : Ref[Bool] = { val: false, }
      let key_res : Ref[Result[String, String]] = {
        val: Err("DCAppAttestService::generateKey timed out"),
      }
      service.generate_key(fn(opt_key, opt_err) {
        match (opt_key, opt_err) {
          (Some(ns_key), _) => key_res.val = Ok(ns_key.to_string())
          (_, Some(err)) => key_res.val = Err("App Attest key error: \{err}")
          (None, None) =>
            key_res.val = Err("App Attest generateKey returned nil")
        }
        done.val = true
      })
      let mut ticks = 0
      while !done.val && ticks < 200 {
        @Foundation.NSRunLoop::current_run_loop().run_until_date(
          @Foundation.NSDate::date_with_time_interval_since_now(0.01),
        )
        ticks += 1
      }
      match key_res.val {
        Ok(k) => {
          self.cached_key_id = Some(k)
          k
        }
        Err(msg) => return Err(msg)
      }
    }
  }
  let client_hash = @caps_crypto.sha256_bytes(@utf8.encode(nonce))
  let hash_data = @Foundation.NSData::from_bytes(client_hash)
  let attest_done : Ref[Bool] = { val: false, }
  let attest_res : Ref[Result[String, String]] = {
    val: Err("DCAppAttestService::attestKey timed out"),
  }
  service.attest_key(key_id, client_data_hash=hash_data, completion_handler=fn(
    opt_data,
    opt_err,
  ) {
    match (opt_data, opt_err) {
      (Some(data), _) => {
        let b64 = data.base64_encoded_string_with_options(
          @Objc2Runtime.Bitflags::empty(),
        )
        attest_res.val = Ok(b64)
      }
      (_, Some(err)) => attest_res.val = Err("App Attest error: \{err}")
      (None, None) => attest_res.val = Err("App Attest returned nil data")
    }
    attest_done.val = true
  })
  let mut ticks = 0
  while !attest_done.val && ticks < 200 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  match attest_res.val {
    Ok(token_b64) =>
      Ok({
        provider: "apple-app-attest",
        key_id,
        token_b64,
        nonce,
        issued_at_ms: watchos_now_ms(),
      })
    Err(msg) => Err(msg)
  }
}

///|
/// watchOS does not include AppTrackingTransparency (`ATTrackingManager`).
pub impl @caps_compliance.ComplianceDriver for WatchOsComplianceDriver with fn tracking_status(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for WatchOsComplianceDriver with fn request_tracking_auth(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for WatchOsComplianceDriver with fn request_age_signal(
  _self,
) {
  Ok(@caps_compliance.AgeSignalBracket::Unknown)
}

// ============================================================================
// 14. Analytics (`NSUserDefaults` persisted GA4 consent + Measurement Protocol)
// ============================================================================

///|
fn watchos_parse_consent_state(
  s : String?,
  default_val : @caps_analytics.ConsentState,
) -> @caps_analytics.ConsentState {
  match s.bind(@caps_analytics.ConsentState::from_wire_name) {
    Some(v) => v
    None => default_val
  }
}

///|
