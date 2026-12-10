///|
/// Platform implementation of `opraying/caps/Analytics` (WatchOsAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsAnalyticsDriver {
  defaults_prefix : String
  mut enabled : Bool
  mut consent_state : @caps_analytics.AnalyticsConsent
  mut instance_id : String
  mut user_id : String?
  user_properties : Map[String, String]
  default_params : Map[String, @caps_analytics.AnalyticsParamValue]
  pending_events : Array[@caps_analytics.AnalyticsEvent]
}

///|
pub fn WatchOsAnalyticsDriver::new(
  defaults_prefix~ : String = "holt.analytics.watchos.",
) -> WatchOsAnalyticsDriver {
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
    analytics_storage=watchos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.analytics_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_storage=watchos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_user_data=watchos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_user_data"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_personalization=watchos_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_personalization"),
      @caps_analytics.ConsentState::Granted,
    ),
  )
  let user_id = defaults.get_string(defaults_prefix + "user_id")
  {
    defaults_prefix,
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
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn log_event(
  self,
  event,
) {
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
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn set_user_id(
  self,
  uid,
) {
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
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  match value {
    Some(v) => self.user_properties[name] = v
    None => ignore(self.user_properties.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  match value {
    Some(v) => self.default_params[name] = v
    None => ignore(self.default_params.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  self.enabled = enabled
  @Foundation.NSUserDefaults::standard_user_defaults().set_bool(
    enabled,
    self.defaults_prefix + "enabled",
  )
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn is_enabled(
  self,
) {
  self.enabled
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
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
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn consent(
  self,
) {
  self.consent_state
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn app_instance_id(
  self,
) {
  Some(self.instance_id)
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn reset(
  self,
) {
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  let fresh = @Foundation.NSUUID::uuid().uuid_string()
  self.instance_id = fresh
  defaults.set_string(fresh, self.defaults_prefix + "app_instance_id")
  self.user_id = None
  defaults.remove(self.defaults_prefix + "user_id")
  self.user_properties.clear()
  self.default_params.clear()
  self.pending_events.clear()
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WatchOsAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  let props : Array[(String, String)] = []
  self.user_properties.each(fn(k, v) { props.push((k, v)) })
  let events = self.pending_events.copy()
  self.pending_events.clear()
  Ok(
    @caps_analytics.build_ga4_mp_payload_json(
      self.instance_id,
      self.user_id,
      props,
      events,
    ),
  )
}

// ============================================================================
// 15. ImageEdit (`ImageIO` / `CoreGraphics` `CGImage` + pure RGBA/PNG codec)
// ============================================================================

///|
fn watchos_encode_cg_jpeg(
  image : @CoreGraphics.CGImage,
  quality : Int32,
) -> Bytes? {
  let q_clamped = if quality < 1 {
    1
  } else if quality > 100 {
    100
  } else {
    quality
  }
  let q_f = q_clamped.to_double() / 100.0
  let mut_data = match @CoreFoundation.cf_data_create_mutable(0L) {
    Some(d) => d
    None => return None
  }
  let uti_cf = match @CoreFoundation.cfstring_from_string("public.jpeg") {
    Some(s) => s
    None => return None
  }
  let props_opt = match
    (
      @ImageIO.k_cg_image_destination_lossy_compression_quality(),
      @CoreFoundation.cf_number_f64(q_f),
    ) {
    (Some(k), Some(n)) =>
      @CoreFoundation.cf_dictionary_from_pairs([(k, n.as_cftype())])
    _ => None
  }
  mut_data.with_raw(fn(md) {
    let dest = match
      uti_cf.with_raw(fn(u) {
        @ImageIO.cg_image_destination_create_with_data(md, u, 1UL, None)
      }) {
      Some(d) => d
      None => return None
    }
    let ok = dest.with_raw(fn(d) {
      match props_opt {
        Some(p) =>
          p.with_raw(fn(raw_p) {
            @ImageIO.cg_image_destination_add_image(d, image, Some(raw_p))
          })
        None => @ImageIO.cg_image_destination_add_image(d, image, None)
      }
      @ImageIO.cg_image_destination_finalize(d)
    })
    if ok {
      Some(@CoreFoundation.cf_data_to_bytes(md))
    } else {
      None
    }
  })
}

///|
fn watchos_encode_rgba_with_imageio(
  img : @caps_imageedit.RgbaImage,
  format : @caps_imageedit.ImageOutputFormat,
) -> Result[Bytes, String] {
  match format {
    @caps_imageedit.ImageOutputFormat::Png =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match
            cg.with_raw(fn(raw) {
              @ImageIO.cg_image_encode_to_bytes(raw, "public.png")
            }) {
            Some(bytes) => Ok(bytes)
            None => Ok(@caps_imageedit.encode_rgba_png(img))
          }
        None => Ok(@caps_imageedit.encode_rgba_png(img))
      }
    @caps_imageedit.ImageOutputFormat::Jpeg(quality) =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match cg.with_raw(fn(raw) { watchos_encode_cg_jpeg(raw, quality) }) {
            Some(bytes) => Ok(bytes)
            None => Err("ImageIO JPEG encoding failed")
          }
        None => Err("CoreGraphics failed to create CGImage for JPEG encoding")
      }
  }
}

///|
