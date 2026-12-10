///|
/// Platform implementation of `opraying/caps/Analytics` (TvOsAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsAnalyticsDriver {
  priv defaults_prefix : String
  priv mem : @caps_analytics.MemoryAnalyticsDriver?
  priv mut enabled : Bool
  priv mut consent_state : @caps_analytics.AnalyticsConsent
  priv mut instance_id : String
  priv mut user_id : String?
  priv user_properties : Map[String, String]
  priv default_params : Map[String, @caps_analytics.AnalyticsParamValue]
  priv pending_events : Array[@caps_analytics.AnalyticsEvent]
}

///|
pub fn TvOsAnalyticsDriver::new(
  headless~ : Bool = false,
  defaults_prefix~ : String = "caps.analytics.tvos.",
) -> TvOsAnalyticsDriver {
  if headless {
    return {
      defaults_prefix,
      mem: Some(@caps_analytics.MemoryAnalyticsDriver::new()),
      enabled: true,
      consent_state: @caps_analytics.AnalyticsConsent::all_granted(),
      instance_id: "tvos-headless",
      user_id: None,
      user_properties: {},
      default_params: {},
      pending_events: [],
    }
  }
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  let id_key = defaults_prefix + "app_instance_id"
  let instance_id = match defaults.get_string(id_key) {
    Some(existing) if existing != "" => existing
    _ => {
      let fresh = @Foundation.NSUUID::uuid().uuid_string()
      defaults.set_string(fresh, id_key)
      fresh
    }
  }
  let enabled_key = defaults_prefix + "enabled"
  let enabled = match @Foundation.user_defaults_get_bool(enabled_key) {
    Some(b) => b
    None => true
  }
  let consent_state = @caps_analytics.AnalyticsConsent::new(
    analytics_storage=tvos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.analytics_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_storage=tvos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_user_data=tvos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_user_data"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_personalization=tvos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_personalization"),
      @caps_analytics.ConsentState::Granted,
    ),
  )
  let user_id = defaults.get_string(defaults_prefix + "user_id")
  {
    defaults_prefix,
    mem: None,
    enabled,
    consent_state,
    instance_id,
    user_id,
    user_properties: {},
    default_params: {},
    pending_events: [],
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn log_event(
  self,
  event,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::log_event(m, event)
    None => ()
  }
  match @caps_analytics.validate_analytics_event(event) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !self.enabled ||
    self.consent_state.analytics_storage == @caps_analytics.ConsentState::Denied {
    return Ok(())
  }
  let merged_params : Array[(String, @caps_analytics.AnalyticsParamValue)] = []
  let overridden : Map[String, Bool] = Map([])
  for pair in event.params {
    overridden[pair.0] = true
  }
  self.default_params.each(fn(k, v) {
    if !overridden.contains(k) {
      merged_params.push((k, v))
    }
  })
  for pair in event.params {
    merged_params.push(pair)
  }
  self.pending_events.push({ ..event, params: merged_params, })
  Ok(())
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn set_user_id(
  self,
  uid,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::set_user_id(m, uid)
    None => ()
  }
  self.user_id = uid
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  let key = self.defaults_prefix + "user_id"
  match uid {
    Some(s) => defaults.set_string(s, key)
    None => defaults.remove(key)
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  match self.mem {
    Some(m) =>
      return @caps_analytics.AnalyticsDriver::set_user_property(m, name, value)
    None => ()
  }
  match value {
    Some(v) => self.user_properties[name] = v
    None => ignore(self.user_properties.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  match self.mem {
    Some(m) =>
      return @caps_analytics.AnalyticsDriver::set_default_param(m, name, value)
    None => ()
  }
  match value {
    Some(v) => self.default_params[name] = v
    None => ignore(self.default_params.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::set_enabled(m, enabled)
    None => ()
  }
  self.enabled = enabled
  @Foundation.NSUserDefaults::standard_user_defaults().set_bool(
    enabled,
    self.defaults_prefix + "enabled",
  )
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn is_enabled(
  self,
) {
  match self.mem {
    Some(m) => @caps_analytics.AnalyticsDriver::is_enabled(m)
    None => self.enabled
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::set_consent(m, consent)
    None => ()
  }
  self.consent_state = consent
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  defaults.set_string(
    consent.analytics_storage.wire_name(),
    self.defaults_prefix + "consent.analytics_storage",
  )
  defaults.set_string(
    consent.ad_storage.wire_name(),
    self.defaults_prefix + "consent.ad_storage",
  )
  defaults.set_string(
    consent.ad_user_data.wire_name(),
    self.defaults_prefix + "consent.ad_user_data",
  )
  defaults.set_string(
    consent.ad_personalization.wire_name(),
    self.defaults_prefix + "consent.ad_personalization",
  )
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn consent(
  self,
) {
  match self.mem {
    Some(m) => @caps_analytics.AnalyticsDriver::consent(m)
    None => self.consent_state
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn app_instance_id(
  self,
) {
  match self.mem {
    Some(m) => @caps_analytics.AnalyticsDriver::app_instance_id(m)
    None => Some(self.instance_id)
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn reset(
  self,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::reset(m)
    None => ()
  }
  self.user_id = None
  self.user_properties.clear()
  self.default_params.clear()
  self.pending_events.clear()
  self.instance_id = @Foundation.NSUUID::uuid().uuid_string()
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  defaults.set_string(
    self.instance_id,
    self.defaults_prefix + "app_instance_id",
  )
  defaults.remove(self.defaults_prefix + "user_id")
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for TvOsAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  match self.mem {
    Some(m) => return @caps_analytics.AnalyticsDriver::flush_ga4_payload(m)
    None => ()
  }
  let props : Array[(String, String)] = []
  self.user_properties.each(fn(k, v) { props.push((k, v)) })
  let payload = @caps_analytics.build_ga4_mp_payload_json(
    self.instance_id,
    self.user_id,
    props,
    self.pending_events,
  )
  self.pending_events.clear()
  Ok(payload)
}

// ============================================================================
// 9. TvOsVisionDriver (`Vision`: Barcodes, OCR, Faces)
// ============================================================================

///|
fn tvos_vision_rect_from_cg(
  rect : @CoreFoundation.CGRect,
) -> @caps_vision.VisionRect {
  @apple_common.apple_vision_rect_from_cg(rect)
}

///|
fn tvos_vision_symbology(raw : String) -> @caps_vision.BarcodeSymbology {
  @apple_common.apple_vision_symbology(raw)
}

///|
