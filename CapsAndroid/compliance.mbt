///|
/// Platform implementation of `opraying/caps/Compliance` (AndroidComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidComplianceDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_compliance.MemoryComplianceDriver
  priv mut integrity_provider : ((String) -> Result[
    @caps_compliance.AttestationToken,
    String,
  ])?
  priv mut age_signal_provider : (() -> Result[
    @caps_compliance.AgeSignalBracket,
    String,
  ])?
}

///|
pub fn AndroidComplianceDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidComplianceDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_compliance.MemoryComplianceDriver::new(
      available=true,
      provider="play-integrity",
      key_id="android-play-integrity",
      tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
      prompt_result=@caps_compliance.TrackingAuthStatus::NotApplicable,
      age_signal=@caps_compliance.AgeSignalBracket::Unknown,
    ),
    integrity_provider: None,
    age_signal_provider: None,
  }
}

///|
/// Attaches a Play Integrity (`StandardIntegrityManager`) attestation callback.
pub fn AndroidComplianceDriver::set_integrity_provider(
  self : AndroidComplianceDriver,
  provider : ((String) -> Result[@caps_compliance.AttestationToken, String])?,
) -> Unit {
  self.integrity_provider = provider
}

///|
/// Attaches a Play Age Signals / supervised-account age bracket callback.
pub fn AndroidComplianceDriver::set_age_signal_provider(
  self : AndroidComplianceDriver,
  provider : (() -> Result[@caps_compliance.AgeSignalBracket, String])?,
) -> Unit {
  self.age_signal_provider = provider
}

///|
/// Configures the simulated age signal bracket for headless testing.
pub fn AndroidComplianceDriver::set_age_signal(
  self : AndroidComplianceDriver,
  bracket : @caps_compliance.AgeSignalBracket,
) -> Unit {
  self.mem.set_age_signal(bracket)
}

///|
/// Configures a simulated attestation error for headless testing.
pub fn AndroidComplianceDriver::set_attestation_error(
  self : AndroidComplianceDriver,
  err : String?,
) -> Unit {
  self.mem.set_attestation_error(err)
}

///|
pub impl @caps_compliance.ComplianceDriver for AndroidComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  match self.integrity_provider {
    Some(f) => return f(nonce)
    None => ()
  }
  if self.headless {
    return @caps_compliance.ComplianceDriver::attest_device(self.mem, nonce)
  }
  if !@JniRuntime.is_android() {
    return Err(
      "Play Integrity unavailable outside Android runtime (no integrity provider attached)",
    )
  }
  match resolve_android_context(self.context, self.activity) {
    None => Err("Play Integrity unavailable: no Android Context attached")
    Some(ctx) =>
      if !android_has_play_services(ctx) {
        Err(
          "Play Integrity unavailable: Google Play Services (com.google.android.gms) not installed",
        )
      } else {
        Err(
          "Play Integrity StandardIntegrityManager hook not attached; register via set_integrity_provider",
        )
      }
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for AndroidComplianceDriver with fn tracking_status(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for AndroidComplianceDriver with fn request_tracking_auth(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for AndroidComplianceDriver with fn request_age_signal(
  self,
) {
  match self.age_signal_provider {
    Some(f) => return f()
    None => ()
  }
  if self.headless {
    return @caps_compliance.ComplianceDriver::request_age_signal(self.mem)
  }
  Ok(@caps_compliance.AgeSignalBracket::Unknown)
}

// ============================================================================
// 4. AndroidExtensionsDriver (AppWidget JSON store, ShortcutManager, Asset Packs)
// ============================================================================

///|
/// Validates an asset pack identifier to prevent path separators or traversal.
pub fn android_is_safe_pack_id(pack_id : String) -> Bool {
  let trimmed = pack_id.trim().to_owned()
  if trimmed == "" ||
    trimmed == "." ||
    trimmed == ".." ||
    trimmed.contains("\u0000") ||
    trimmed.contains("/") ||
    trimmed.contains("\\") ||
    trimmed.contains("..") {
    return false
  }
  true
}

///|
/// Validates a relative path inside a Play Asset Delivery pack, blocking NUL
/// bytes, absolute paths, drive prefixes, and `..` traversal components.
pub fn android_is_safe_asset_rel_path(path : String) -> Bool {
  let trimmed = path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") {
    return false
  }
  if trimmed.has_prefix("/") || trimmed.has_prefix("\\") {
    return false
  }
  if trimmed.contains(":") {
    return false
  }
  for part in trimmed.split("/") {
    if part == ".." {
      return false
    }
  }
  for part in trimmed.split("\\") {
    if part == ".." {
      return false
    }
  }
  true
}

///|
fn encode_widget_timeline_json(
  kind : String,
  family : @caps_extensions.WidgetFamily,
  entries : Array[@caps_extensions.WidgetTimelineEntry],
) -> String {
  let arr : Array[Json] = []
  for entry in entries {
    let eobj : Map[String, Json] = Map([])
    eobj.set("timestamp_ms", Json::number(entry.timestamp_ms.to_double()))
    eobj.set("payload_json", Json::string(entry.payload_json))
    arr.push(Json::object(eobj))
  }
  let root : Map[String, Json] = Map([])
  root.set("kind", Json::string(kind))
  root.set("family", Json::string(family.key()))
  root.set("entries", Json::array(arr))
  Json::object(root).stringify()
}

///|
fn widget_store_key(
  kind : String,
  family : @caps_extensions.WidgetFamily,
) -> String {
  "timeline::\{kind}::\{family.key()}"
}

///|
/// Android OS Extensions driver covering:
/// - AppWidget shared JSON timeline store (`SharedPreferences` + `APPWIDGET_UPDATE` broadcast + in-memory cache)
/// - Dynamic App Shortcuts (`@AndroidContentPm.ShortcutManager` + `ShortcutInfo_Builder` + fallback)
/// - Play Asset Delivery pack state & path-traversal-guarded file reads
