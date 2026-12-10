///|
/// Platform implementation of `opraying/caps/Analytics` (IosAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosAnalyticsDriver {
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
fn ios_parse_consent_state(
  s : String?,
  default_val : @caps_analytics.ConsentState,
) -> @caps_analytics.ConsentState {
  match s.bind(@caps_analytics.ConsentState::from_wire_name) {
    Some(v) => v
    None => default_val
  }
}

///|
pub fn IosAnalyticsDriver::new(
  headless~ : Bool = false,
  defaults_prefix~ : String = "app.analytics.ios.",
) -> IosAnalyticsDriver {
  let mem = @caps_analytics.MemoryAnalyticsDriver::new()
  if headless {
    return {
      headless,
      defaults_prefix,
      mem,
      fb: mem,
      enabled: true,
      consent_state: @caps_analytics.AnalyticsConsent::all_granted(),
      instance_id: "ios-headless",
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
    analytics_storage=ios_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.analytics_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_storage=ios_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_storage"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_user_data=ios_parse_consent_state(
      defaults.get_string(defaults_prefix + "consent.ad_user_data"),
      @caps_analytics.ConsentState::Granted,
    ),
    ad_personalization=ios_parse_consent_state(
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
    user_properties: {},
    default_params: {},
    pending_events: [],
  }
}

///|
pub fn IosAnalyticsDriver::fallback(
  self : IosAnalyticsDriver,
) -> @caps_analytics.MemoryAnalyticsDriver {
  self.mem
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn log_event(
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
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn set_user_id(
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
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  if self.headless {
    return self.fb.set_user_property(name, value)
  }
  match value {
    Some(v) => self.user_properties[name] = v
    None => ignore(self.user_properties.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  if self.headless {
    return self.fb.set_default_param(name, value)
  }
  match value {
    Some(v) => self.default_params[name] = v
    None => ignore(self.default_params.remove(name))
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn set_enabled(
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
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn is_enabled(
  self,
) {
  if self.headless {
    return self.fb.is_enabled()
  }
  self.enabled
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn set_consent(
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
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn consent(
  self,
) {
  if self.headless {
    return self.fb.consent()
  }
  self.consent_state
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn app_instance_id(
  self,
) {
  if self.headless {
    return self.fb.app_instance_id()
  }
  Some(self.instance_id)
}

///|
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn reset(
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
pub impl @caps_analytics.AnalyticsDriver for IosAnalyticsDriver with fn flush_ga4_payload(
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
// Host-safe inline tests (headless + honest non-headless paths)
// ============================================================================

///|
test "IosPhotosDriver, IosImageEditDriver, IosAnalyticsDriver headless & honest native paths" {
  // Photos headless
  let photos_h_drv = IosPhotosDriver::new(headless=true)
  let photos_h = @caps_photos.PhotosHost::new(photos_h_drv)
  assert_eq(
    photos_h.access_status(),
    @caps_photos.PhotoAccessStatus::Authorized,
  )
  photos_h_drv
  .fallback()
  .set_access_status(@caps_photos.PhotoAccessStatus::Limited)
  assert_true(photos_h.manage_limited_library() is Ok(_))
  // Photos non-headless on host without UIKit: honest Err for manage_limited_library
  let photos_nat = @caps_photos.PhotosHost::new(
    IosPhotosDriver::new(headless=false),
  )
  assert_true(photos_nat.manage_limited_library() is Err(_))

  // ImageEdit headless + real ImageIO PNG/JPEG round-trip on disk
  let ie_h = @caps_imageedit.ImageEditHost::new(
    ios_image_edit_driver(headless=true),
  )
  assert_true(ie_h.is_native_codec_available())
  let ie_nat = @caps_imageedit.ImageEditHost::new(
    ios_image_edit_driver(headless=false),
  )
  assert_true(ie_nat.is_native_codec_available())
  let src_png = match
    @caps_imageedit.RgbaImage::solid(4, 4, b'\x10', b'\x80', b'\xE0', b'\xFF') {
    Ok(img) => @caps_imageedit.encode_rgba_png(img)
    Err(_) => b""
  }
  let src_path = "/tmp/app-ios-ie-src.png"
  let dst_png = "/tmp/app-ios-ie-dst.png"
  let dst_jpg = "/tmp/app-ios-ie-dst.jpg"
  assert_true(
    @Foundation.NSData::from_bytes(src_png).write_to_url_atomically(
      @Foundation.NSURL::file_url_with_path(src_path),
      true,
    ),
  )
  assert_eq(
    ie_nat.edit_image_file(
      src_path,
      dst_png,
      [@caps_imageedit.ImageEditOp::Resize(2, 2)],
      @caps_imageedit.ImageOutputFormat::Png,
    ),
    Ok((2, 2)),
  )
  assert_eq(
    ie_nat.edit_image_file(
      src_path,
      dst_jpg,
      [@caps_imageedit.ImageEditOp::Flip(true, false)],
      @caps_imageedit.ImageOutputFormat::Jpeg(80),
    ),
    Ok((4, 4)),
  )
  let fm = @Foundation.NSFileManager::default_manager()
  ignore(fm.remove_item_at_path(src_path)) catch {
    _ => ()
  }
  ignore(fm.remove_item_at_path(dst_png)) catch {
    _ => ()
  }
  ignore(fm.remove_item_at_path(dst_jpg)) catch {
    _ => ()
  }

  // Analytics real NSUserDefaults-backed persistence & GA4 flush
  let prefix = "app.test.ios.analytics."
  let ana = @caps_analytics.AnalyticsHost::new(
    IosAnalyticsDriver::new(headless=false, defaults_prefix=prefix),
  )
  assert_true(ana.app_instance_id() is Some(_))
  assert_true(ana.set_user_id(Some("u-42")))
  assert_true(ana.set_user_property("tier", Some("pro")))
  assert_true(
    ana.log_event(@caps_analytics.AnalyticsEvent::new("app_open")) is Ok(_),
  )
  let payload = ana.flush_ga4_payload()
  assert_true(
    match payload {
      Ok(j) => j.contains("app_open") && j.contains("u-42")
      Err(_) => false
    },
  )
  let defs = @Foundation.NSUserDefaults::standard_user_defaults()
  defs.remove(prefix + "app_instance_id")
  defs.remove(prefix + "user_id")
  defs.remove(prefix + "enabled")

  // RecentDocs on iOS is honest NoopRecentDocsDriver (unsupported)
  let rd = @caps_desktop_io.RecentDocsHost::new(
    @caps_desktop_io.NoopRecentDocsDriver::new(),
  )
  assert_false(rd.is_supported())
}

///|
test "IosShareDriver, IosAuthDriver Google, IosDeviceDriver splash/bars/fold" {
  // Share headless + honest non-headless (on macOS host without UIKit/MessageUI)
  let sh_h = @caps_share.ShareHost::new(IosShareDriver::new(headless=true))
  assert_true(sh_h.can_compose_mail())
  assert_true(sh_h.can_compose_message())
  assert_true(
    sh_h.open_in_app_browser(
      @caps_share.InAppBrowserSpec::new("https://example.com"),
    )
    is Ok(_),
  )
  assert_true(sh_h.close_in_app_browser())
  let sh_nat_drv = IosShareDriver::new(headless=false)
  let sh_nat = @caps_share.ShareHost::new(sh_nat_drv)
  sh_nat_drv.push_inbound_share(
    @caps_share.SharedInboundItem::new(
      @caps_share.InboundShareKind::Text,
      text=Some("hello"),
    ),
  )
  assert_eq(sh_nat.drain_inbound_shares().length(), 1)
  assert_eq(sh_nat.drain_inbound_shares().length(), 0)
  // On host without MessageUI, compose_message returns honest Unavailable
  assert_true(
    sh_nat.compose_message(@caps_share.MessageComposeSpec::new(body="hi"))
    is @caps_share.ComposeOutcome::Unavailable(_),
  )

  // Auth Google headless + missing client ID honest Unavailable
  let auth_h = @caps_auth.AuthHost::new(IosAuthDriver::new(headless=true))
  let mut got_h : @caps_auth.GoogleAuthResult? = None
  auth_h.sign_in_with_google(
    @caps_auth.GoogleSignInRequest::new(
      @caps_auth.GoogleAuthClients::new(
        ios_client_id=Some("123.apps.googleusercontent.com"),
      ),
    ),
    fn(r) { got_h = Some(r) },
  )
  assert_true(got_h is Some(@caps_auth.GoogleAuthResult::SignedIn(_)))
  assert_true(auth_h.sign_out_google() is Ok(_))

  let auth_nat = @caps_auth.AuthHost::new(IosAuthDriver::new(headless=false))
  let mut got_nat : @caps_auth.GoogleAuthResult? = None
  auth_nat.sign_in_with_google(
    @caps_auth.GoogleSignInRequest::new(@caps_auth.GoogleAuthClients::new()),
    fn(r) { got_nat = Some(r) },
  )
  assert_true(got_nat is Some(@caps_auth.GoogleAuthResult::Unavailable(_)))

  // Device splash/bars/screenshot/fold
  let dev_nat = @caps_device.DeviceHost::new(
    IosDeviceDriver::new(headless=false),
  )
  assert_true(dev_nat.hold_splash_screen())
  assert_true(dev_nat.is_splash_held())
  assert_true(dev_nat.hide_splash_screen())
  assert_false(dev_nat.is_splash_held())
  let fold = dev_nat.fold_info()
  assert_eq(fold.posture, @caps_device.DevicePosture::Flat)
  assert_eq(fold.hinge_rect, None)
  let mut shot_count = 0
  let sid = dev_nat.on_user_screenshot(fn(_ev) { shot_count += 1 })
  assert_true(sid > 0)
  @Foundation.NSNotificationCenter::default_center().post_name(
    @UIKit.ui_application_user_did_take_screenshot_notification().unwrap_or(
      "UIApplicationUserDidTakeScreenshotNotification",
    ),
    None,
  )
  assert_eq(shot_count, 1)
  assert_true(dev_nat.off_user_screenshot(sid))
}
