///|
/// Platform implementation of `opraying/caps/Compliance` (TvOsComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsComplianceDriver {
  priv mem : @caps_compliance.MemoryComplianceDriver?
  priv mut cached_key_id : String?
}

///|
pub fn TvOsComplianceDriver::new(
  headless~ : Bool = false,
) -> TvOsComplianceDriver {
  let mem = if headless {
    Some(
      @caps_compliance.MemoryComplianceDriver::new(provider="apple-app-attest"),
    )
  } else {
    None
  }
  { mem, cached_key_id: None, }
}

///|
pub impl @caps_compliance.ComplianceDriver for TvOsComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  match self.mem {
    Some(m) => return @caps_compliance.ComplianceDriver::attest_device(m, nonce)
    None => ()
  }
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  if @DeviceCheck.DCAppAttestService::static_class() is None {
    return Err("DeviceCheck DCAppAttestService unavailable")
  }
  let service = @DeviceCheck.DCAppAttestService::shared_service()
  if !service.is_supported() {
    return Err(
      "DCAppAttestService unsupported on this device or unsigned build",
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
      while !done.val && ticks < 500 {
        @Foundation.NSRunLoop::current_run_loop().run_until_date(
          @Foundation.NSDate::date_with_time_interval_since_now(0.02),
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
  while !attest_done.val && ticks < 500 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.02),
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
        issued_at_ms: tvos_now_ms(),
      })
    Err(msg) => Err(msg)
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for TvOsComplianceDriver with fn tracking_status(
  self,
) {
  match self.mem {
    Some(m) => @caps_compliance.ComplianceDriver::tracking_status(m)
    None =>
      if @AppTrackingTransparency.ATTrackingManager::static_class() is None {
        @caps_compliance.TrackingAuthStatus::NotApplicable
      } else {
        tvos_att_status_to_cap(
          @AppTrackingTransparency.ATTrackingManager::tracking_authorization_status(),
        )
      }
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for TvOsComplianceDriver with fn request_tracking_auth(
  self,
) {
  match self.mem {
    Some(m) =>
      return @caps_compliance.ComplianceDriver::request_tracking_auth(m)
    None => ()
  }
  if @AppTrackingTransparency.ATTrackingManager::static_class() is None {
    return @caps_compliance.TrackingAuthStatus::NotApplicable
  }
  let current = tvos_att_status_to_cap(
    @AppTrackingTransparency.ATTrackingManager::tracking_authorization_status(),
  )
  if current != @caps_compliance.TrackingAuthStatus::NotDetermined {
    return current
  }
  if @Foundation.NSBundle::main_bundle().bundle_identifier() is None {
    return current
  }
  let done : Ref[Bool] = { val: false, }
  let result_status : Ref[@caps_compliance.TrackingAuthStatus] = {
    val: current,
  }
  @AppTrackingTransparency.ATTrackingManager::request_tracking_authorization(fn(
    st,
  ) {
    result_status.val = tvos_att_status_to_cap(st)
    done.val = true
  })
  let mut ticks = 0
  while !done.val && ticks < 1500 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.02),
    )
    ticks += 1
  }
  result_status.val
}

///|
pub impl @caps_compliance.ComplianceDriver for TvOsComplianceDriver with fn request_age_signal(
  self,
) {
  match self.mem {
    Some(m) => @caps_compliance.ComplianceDriver::request_age_signal(m)
    None => Ok(@caps_compliance.AgeSignalBracket::Unknown)
  }
}

// ============================================================================
// 8. TvOsAnalyticsDriver (`NSUserDefaults` Consent Mode v2 + GA4 Measurement Protocol)
// ============================================================================

///|
fn tvos_parse_consent_state(
  s : String?,
  default_val : @caps_analytics.ConsentState,
) -> @caps_analytics.ConsentState {
  match s.bind(@caps_analytics.ConsentState::from_wire_name) {
    Some(v) => v
    None => default_val
  }
}

///|
