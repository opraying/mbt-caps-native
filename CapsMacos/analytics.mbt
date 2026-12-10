///|
/// Platform implementation of `opraying/caps/Analytics` (MacosAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosAnalyticsDriver {
  headless : Bool
  defaults_prefix : String
  mem : @caps_analytics.MemoryAnalyticsDriver
  fb : &@caps_analytics.AnalyticsDriver
  mut enabled : Bool
  mut consent_state : @caps_analytics.AnalyticsConsent
  mut instance_id : String
  mut user_id : String?
  user_properties : Map[String, String]
  default_params : Map[String, @caps_analytics.AnalyticsParamValue]
  pending_events : Array[@caps_analytics.AnalyticsEvent]
}

///|
fn macos_parse_consent_state(
  s : String?,
  default_val : @caps_analytics.ConsentState,
) -> @caps_analytics.ConsentState {
  match s.bind(@caps_analytics.ConsentState::from_wire_name) {
    Some(v) => v
    None => default_val
  }
}

///|
pub fn MacosAnalyticsDriver::new(
  headless~ : Bool = false,
  defaults_prefix~ : String = "app.analytics.macos.",
) -> MacosAnalyticsDriver {
  let mem = @caps_analytics.MemoryAnalyticsDriver::new()
  if headless {
    return {
      headless,
      defaults_prefix,
      mem,
      fb: mem,
      enabled: true,
      consent_state: @caps_analytics.AnalyticsConsent::all_granted(),
      instance_id: "macos-headless",
      user_id: None,
      user_properties: Map([]),
      default_params: Map([]),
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
    analytics_storage=macos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.analytics_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_storage=macos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_user_data=macos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_user_data"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_personalization=macos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_personalization"),
      @caps_analytics.ConsentState::Granted,
    ),
  )
  let user_id = defaults.get_string(defaults_prefix + "user_id")
  {
    headless,
    defaults_prefix,
    mem,
    fb: mem,
    enabled,
    consent_state,
    instance_id,
    user_id,
    user_properties: Map([]),
    default_params: Map([]),
    pending_events: [],
  }
}

///|
pub fn MacosAnalyticsDriver::fallback(
  self : MacosAnalyticsDriver,
) -> @caps_analytics.MemoryAnalyticsDriver {
  self.mem
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn log_event(
  self,
  event,
) {
  if self.headless {
    return self.fb.log_event(event)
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
    overridden.set(pair.0, true)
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
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn set_user_id(
  self,
  uid,
) {
  if self.headless {
    return self.fb.set_user_id(uid)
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
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  if self.headless {
    return self.fb.set_user_property(name, value)
  }
  match value {
    Some(v) => self.user_properties.set(name, v)
    None => self.user_properties.remove(name)
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  if self.headless {
    return self.fb.set_default_param(name, value)
  }
  match value {
    Some(v) => self.default_params.set(name, v)
    None => self.default_params.remove(name)
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  if self.headless {
    return self.fb.set_enabled(enabled)
  }
  self.enabled = enabled
  @Foundation.NSUserDefaults::standard_user_defaults().set_bool(
    enabled,
    self.defaults_prefix + "enabled",
  )
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn is_enabled(
  self,
) {
  if self.headless {
    return self.fb.is_enabled()
  }
  self.enabled
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
  if self.headless {
    return self.fb.set_consent(consent)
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
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn consent(
  self,
) {
  if self.headless {
    return self.fb.consent()
  }
  self.consent_state
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn app_instance_id(
  self,
) {
  if self.headless {
    return self.fb.app_instance_id()
  }
  Some(self.instance_id)
}

///|
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn reset(
  self,
) {
  if self.headless {
    return self.fb.reset()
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
pub impl @caps_analytics.AnalyticsDriver for MacosAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  if self.headless {
    return self.fb.flush_ga4_payload()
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
// 4. RecentDocs (`AppKit::NSDocumentController`)
// ============================================================================

///|
