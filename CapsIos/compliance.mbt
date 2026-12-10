///|
/// Platform implementation of `opraying/caps/Compliance` (IosComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosComplianceDriver {
  headless : Bool
  fallback : @caps_compliance.MemoryComplianceDriver
  mut cached_key_id : String?
  mut age_signal_override : @caps_compliance.AgeSignalBracket?
}

///|
pub fn IosComplianceDriver::new(
  headless~ : Bool = false,
) -> IosComplianceDriver {
  {
    headless,
    fallback: @caps_compliance.MemoryComplianceDriver::new(
      provider="apple-app-attest",
    ),
    cached_key_id: None,
    age_signal_override: None,
  }
}

///|
fn IosComplianceDriver::is_native_active(self : IosComplianceDriver) -> Bool {
  !self.headless && @UIKit.is_uikit_available()
}

///|
/// Configures an explicit age signal bracket when supplied by an app-level flow.
pub fn IosComplianceDriver::set_age_signal_override(
  self : IosComplianceDriver,
  bracket : @caps_compliance.AgeSignalBracket?,
) -> Unit {
  self.age_signal_override = bracket
  match bracket {
    Some(b) => self.fallback.set_age_signal(b)
    None => ()
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for IosComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  if self.headless {
    return @caps_compliance.ComplianceDriver::attest_device(
      self.fallback,
      nonce,
    )
  }
  if !self.is_native_active() {
    return Err("iOS DeviceCheck App Attest requires UIKit runtime")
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
        issued_at_ms: ios_store_now_ms(),
      })
    Err(msg) => Err(msg)
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for IosComplianceDriver with fn tracking_status(
  self,
) {
  if self.headless {
    return @caps_compliance.ComplianceDriver::tracking_status(self.fallback)
  }
  if !self.is_native_active() {
    return @caps_compliance.TrackingAuthStatus::NotApplicable
  }
  if @AppTrackingTransparency.ATTrackingManager::static_class() is None {
    return @caps_compliance.TrackingAuthStatus::NotApplicable
  }
  ios_att_status_to_cap(
    @AppTrackingTransparency.ATTrackingManager::tracking_authorization_status(),
  )
}

///|
pub impl @caps_compliance.ComplianceDriver for IosComplianceDriver with fn request_tracking_auth(
  self,
) {
  if self.headless {
    return @caps_compliance.ComplianceDriver::request_tracking_auth(
      self.fallback,
    )
  }
  if !self.is_native_active() {
    return @caps_compliance.TrackingAuthStatus::NotApplicable
  }
  if @AppTrackingTransparency.ATTrackingManager::static_class() is None {
    return @caps_compliance.TrackingAuthStatus::NotApplicable
  }
  let current = ios_att_status_to_cap(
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
    result_status.val = ios_att_status_to_cap(st)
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
pub impl @caps_compliance.ComplianceDriver for IosComplianceDriver with fn request_age_signal(
  self,
) {
  if self.headless {
    return @caps_compliance.ComplianceDriver::request_age_signal(self.fallback)
  }
  match self.age_signal_override {
    Some(bracket) => Ok(bracket)
    None => Ok(@caps_compliance.AgeSignalBracket::Unknown)
  }
}

// ============================================================================
// 3. Extensions (App Group JSON Widgets & Live Activities, Shortcuts, Assets)
// ============================================================================

///|
fn ios_dismissal_policy_json(
  policy : @caps_extensions.LiveActivityDismissalPolicy,
) -> Json {
  let obj : Map[String, Json] = Map([])
  match policy {
    @caps_extensions.LiveActivityDismissalPolicy::Immediate =>
      obj.set("mode", Json::string("immediate"))
    @caps_extensions.LiveActivityDismissalPolicy::Default =>
      obj.set("mode", Json::string("default"))
    @caps_extensions.LiveActivityDismissalPolicy::After(ts_ms) => {
      obj.set("mode", Json::string("after"))
      obj.set("after_ms", Json::number(ts_ms.to_double()))
    }
  }
  Json::object(obj)
}

///|
/// iOS OS Extensions driver wiring App Group shared JSON persistence for
/// Widgets (`app-widgets/<kind>.json`) & Live Activities
/// (`live-activities/<id>.json`), `UIApplicationShortcutItem` App
/// Shortcuts, and `BackgroundAssets` (`BADownloadManager`) / On-Demand
/// Resources (`NSBundleResourceRequest`) asset packs with guarded file reads.
