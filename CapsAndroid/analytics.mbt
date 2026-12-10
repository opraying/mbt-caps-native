///|
/// Platform implementation of `opraying/caps/Analytics` (AndroidAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidAnalyticsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  prefs_name : String
  priv mem : @caps_analytics.MemoryAnalyticsDriver
  priv mut instance_id : String?
  priv mut enabled : Bool
  priv mut consent_state : @caps_analytics.AnalyticsConsent
  priv mut user_id_val : String?
  priv user_props : Map[String, String]
  priv default_params : Map[String, @caps_analytics.AnalyticsParamValue]
  priv queue : Array[@caps_analytics.AnalyticsEvent]
}

///|
pub fn AndroidAnalyticsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
  prefs_name~ : String = "caps_analytics_v1",
) -> AndroidAnalyticsDriver {
  {
    headless,
    context,
    activity,
    prefs_name,
    mem: @caps_analytics.MemoryAnalyticsDriver::new(
      app_instance_id="android-headless-instance",
      enabled=true,
      consent=@caps_analytics.AnalyticsConsent::all_granted(),
    ),
    instance_id: None,
    enabled: true,
    consent_state: @caps_analytics.AnalyticsConsent::all_granted(),
    user_id_val: None,
    user_props: {},
    default_params: {},
    queue: [],
  }
}

///|
fn AndroidAnalyticsDriver::live_prefs(
  self : AndroidAnalyticsDriver,
) -> @AndroidContent.SharedPreferences? {
  match mg_live_ctx(self.headless, self.context, self.activity) {
    None => None
    Some(ctx) => {
      let sp = ctx.get_shared_preferences(
        self.prefs_name,
        @AndroidContent.Context_MODE_PRIVATE,
      )
      @JniRuntime.check_jni() catch {
        _ => return None
      }
      Some(sp)
    }
  }
}

///|
fn AndroidAnalyticsDriver::ensure_instance_id(
  self : AndroidAnalyticsDriver,
  sp : @AndroidContent.SharedPreferences,
) -> String {
  match self.instance_id {
    Some(id) if id != "" => id
    _ =>
      match sp.get_string("app_instance_id", None) {
        Some(existing) if existing != "" => {
          self.instance_id = Some(existing)
          existing
        }
        _ => {
          let generated = match @JavaUtil.UUID::random_uuid() {
            Some(u) => u.to_string_().unwrap_or("android-instance-0")
            None => "android-instance-0"
          }
          self.instance_id = Some(generated)
          sp.edit().put_string("app_instance_id", Some(generated)).apply()
          generated
        }
      }
  }
}

///|
fn AndroidAnalyticsDriver::hydrate_from_prefs(
  self : AndroidAnalyticsDriver,
  sp : @AndroidContent.SharedPreferences,
) -> Unit {
  ignore(self.ensure_instance_id(sp))
  self.enabled = sp.get_boolean("enabled", self.enabled)
  let a_s = sp
    .get_string("consent_analytics_storage", None)
    .bind(@caps_analytics.ConsentState::from_wire_name)
    .unwrap_or(self.consent_state.analytics_storage)
  let ad_s = sp
    .get_string("consent_ad_storage", None)
    .bind(@caps_analytics.ConsentState::from_wire_name)
    .unwrap_or(self.consent_state.ad_storage)
  let ad_u = sp
    .get_string("consent_ad_user_data", None)
    .bind(@caps_analytics.ConsentState::from_wire_name)
    .unwrap_or(self.consent_state.ad_user_data)
  let ad_p = sp
    .get_string("consent_ad_personalization", None)
    .bind(@caps_analytics.ConsentState::from_wire_name)
    .unwrap_or(self.consent_state.ad_personalization)
  self.consent_state = @caps_analytics.AnalyticsConsent::new(
    analytics_storage=a_s,
    ad_storage=ad_s,
    ad_user_data=ad_u,
    ad_personalization=ad_p,
  )
  match sp.get_string("user_id", None) {
    Some(uid) if uid != "" => self.user_id_val = Some(uid)
    _ => ()
  }
}

///|
fn AndroidAnalyticsDriver::persist_queue_snapshot(
  self : AndroidAnalyticsDriver,
  sp : @AndroidContent.SharedPreferences,
) -> String {
  let cid = self.ensure_instance_id(sp)
  let props : Array[(String, String)] = []
  self.user_props.each(fn(k, v) { props.push((k, v)) })
  let payload = @caps_analytics.build_ga4_mp_payload_json(
    cid,
    self.user_id_val,
    props,
    self.queue,
  )
  sp.edit().put_string("offline_ga4_queue_json", Some(payload)).apply()
  payload
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn log_event(
  self,
  event,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::log_event(self.mem, event)
  }
  match @caps_analytics.validate_analytics_event(event) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let sp = match self.live_prefs() {
    Some(p) => p
    None =>
      return Err(
        "Android Analytics SharedPreferences unavailable: no live Android Context",
      )
  }
  self.hydrate_from_prefs(sp)
  if !self.enabled ||
    self.consent_state.analytics_storage == @caps_analytics.ConsentState::Denied {
    return Ok(())
  }
  let merged_params : Array[(String, @caps_analytics.AnalyticsParamValue)] = []
  self.default_params.each(fn(k, v) { merged_params.push((k, v)) })
  for pair in event.params {
    let mut replaced = false
    for i = 0; i < merged_params.length(); i = i + 1 {
      if merged_params[i].0 == pair.0 {
        merged_params[i] = pair
        replaced = true
        break
      }
    }
    if !replaced {
      merged_params.push(pair)
    }
  }
  self.queue.push(
    @caps_analytics.AnalyticsEvent::new(
      event.name,
      params=merged_params,
      items=event.items,
      timestamp_ms=event.timestamp_ms,
    ),
  )
  ignore(self.persist_queue_snapshot(sp))
  Ok(())
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn set_user_id(
  self,
  user_id,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_user_id(self.mem, user_id)
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      self.user_id_val = user_id
      let ed = sp.edit()
      match user_id {
        Some(u) => ignore(ed.put_string("user_id", Some(u)))
        None => ignore(ed.remove("user_id"))
      }
      ed.apply()
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_user_property(
      self.mem,
      name,
      value,
    )
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      let ed = sp.edit()
      let key = "user_prop_" + name
      match value {
        Some(v) => {
          self.user_props[name] = v
          ignore(ed.put_string(key, Some(v)))
        }
        None => {
          ignore(self.user_props.remove(name))
          ignore(ed.remove(key))
        }
      }
      ed.apply()
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_default_param(
      self.mem,
      name,
      value,
    )
  }
  match self.live_prefs() {
    None => false
    Some(_) => {
      match value {
        Some(v) => self.default_params[name] = v
        None => ignore(self.default_params.remove(name))
      }
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_enabled(self.mem, enabled)
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      self.enabled = enabled
      sp.edit().put_boolean("enabled", enabled).apply()
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn is_enabled(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::is_enabled(self.mem)
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      self.enabled = sp.get_boolean("enabled", self.enabled)
      self.enabled
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_consent(self.mem, consent)
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      self.consent_state = consent
      let ed = sp.edit()
      ignore(
        ed.put_string(
          "consent_analytics_storage",
          Some(consent.analytics_storage.wire_name()),
        ),
      )
      ignore(
        ed.put_string(
          "consent_ad_storage",
          Some(consent.ad_storage.wire_name()),
        ),
      )
      ignore(
        ed.put_string(
          "consent_ad_user_data",
          Some(consent.ad_user_data.wire_name()),
        ),
      )
      ignore(
        ed.put_string(
          "consent_ad_personalization",
          Some(consent.ad_personalization.wire_name()),
        ),
      )
      ed.apply()
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn consent(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::consent(self.mem)
  }
  match self.live_prefs() {
    None => @caps_analytics.AnalyticsConsent::all_denied()
    Some(sp) => {
      self.hydrate_from_prefs(sp)
      self.consent_state
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn app_instance_id(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::app_instance_id(self.mem)
  }
  match self.live_prefs() {
    None => None
    Some(sp) => Some(self.ensure_instance_id(sp))
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn reset(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::reset(self.mem)
  }
  match self.live_prefs() {
    None => false
    Some(sp) => {
      self.instance_id = None
      self.user_id_val = None
      self.user_props.clear()
      self.default_params.clear()
      self.queue.clear()
      sp.edit().clear().apply()
      ignore(self.ensure_instance_id(sp))
      true
    }
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for AndroidAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::flush_ga4_payload(self.mem)
  }
  let sp = match self.live_prefs() {
    Some(p) => p
    None =>
      return Err(
        "Android Analytics SharedPreferences unavailable: no live Android Context",
      )
  }
  self.hydrate_from_prefs(sp)
  let payload = if self.queue.is_empty() {
    match sp.get_string("offline_ga4_queue_json", None) {
      Some(saved) if saved != "" => saved
      _ => {
        let cid = self.ensure_instance_id(sp)
        let props : Array[(String, String)] = []
        self.user_props.each(fn(k, v) { props.push((k, v)) })
        @caps_analytics.build_ga4_mp_payload_json(
          cid,
          self.user_id_val,
          props,
          [],
        )
      }
    }
  } else {
    self.persist_queue_snapshot(sp)
  }
  self.queue.clear()
  sp.edit().remove("offline_ga4_queue_json").apply()
  Ok(payload)
}

// ============================================================================
// Wave 5 Host-Safe Inline Tests (Headless + Honest Non-Headless Behavior)
// ============================================================================

///|
test "Wave 5 AndroidPhotosDriver headless and honest non-headless behavior" {
  let hd = AndroidPhotosDriver::new(headless=true)
  hd.seed_headless_asset(
    @caps_photos.PhotoAsset::new(
      "content://media/external/images/media/42",
      @caps_photos.MediaAssetKind::Photo,
      "IMG_0042.jpg",
      width=1920,
      height=1080,
      mime_type="image/jpeg",
    ),
  )
  let hhost = @caps_photos.PhotosHost::new(hd)
  assert_eq(hhost.access_status(), @caps_photos.PhotoAccessStatus::Authorized)
  match hhost.list_assets(kind=@caps_photos.MediaAssetKind::Photo) {
    Ok(items) => assert_eq(items.length(), 1)
    Err(e) => fail("headless list_assets failed: \{e}")
  }
  assert_true(
    hhost.save_to_library(
      "/tmp/pic.jpg",
      @caps_photos.SaveTargetCollection::Photos,
    )
    is Ok(_),
  )

  // Non-headless on host: honest Unsupported / Err, never silent MemoryPhotosDriver
  let prod = AndroidPhotosDriver::new(headless=false)
  let phost = @caps_photos.PhotosHost::new(prod)
  assert_eq(phost.access_status(), @caps_photos.PhotoAccessStatus::Unsupported)
  match phost.manage_limited_library() {
    Err(msg) => assert_true(msg.contains("iOS-only"))
    Ok(_) => fail("expected iOS-only error for manage_limited_library")
  }
  assert_true(phost.list_assets() is Err(_))
  assert_true(phost.asset_count() is Err(_))
  assert_true(phost.delete_assets(["content://media/1"]) is Err(_))
  assert_eq(phost.on_library_changed(fn() { () }), -1)
}

///|
test "Wave 5 AndroidImageEditDriver headless and honest non-headless behavior" {
  let hd = AndroidImageEditDriver::new(headless=true)
  let img = match
    @caps_imageedit.RgbaImage::solid(8, 4, b'\xFF', b'\x00', b'\x80', b'\xFF') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  hd.seed_headless_image("/in.png", img)
  hd.seed_headless_video_frame("/clip.mp4", img)
  let hhost = @caps_imageedit.ImageEditHost::new(hd)
  assert_true(hhost.is_native_codec_available())
  match
    hhost.edit_image_file(
      "/in.png",
      "/out.png",
      [
        @caps_imageedit.ImageEditOp::Rotate90(1),
        @caps_imageedit.ImageEditOp::Resize(6, 12),
      ],
      @caps_imageedit.ImageOutputFormat::Png,
    ) {
    Ok((w, h)) => {
      assert_eq(w, 6)
      assert_eq(h, 12)
    }
    Err(e) => fail("headless edit_image_file failed: \{e}")
  }
  assert_true(hhost.video_frame_thumbnail("/clip.mp4", 1.0) is Ok(_))

  // Non-headless on host: honest false / Err
  let prod = AndroidImageEditDriver::new(headless=false)
  let phost = @caps_imageedit.ImageEditHost::new(prod)
  assert_false(phost.is_native_codec_available())
  assert_true(
    phost.edit_image_file(
      "/in.png",
      "/out.png",
      [],
      @caps_imageedit.ImageOutputFormat::Png,
    )
    is Err(_),
  )
  assert_true(phost.video_frame_thumbnail("/clip.mp4", 0.5) is Err(_))
}

///|
test "Wave 5 AndroidAnalyticsDriver headless and honest non-headless behavior" {
  let hd = AndroidAnalyticsDriver::new(headless=true)
  let hhost = @caps_analytics.AnalyticsHost::new(hd)
  assert_true(hhost.app_instance_id() is Some(_))
  assert_true(hhost.set_user_id(Some("user-7")))
  assert_true(
    hhost.log_event(
      @caps_analytics.AnalyticsEvent::new("purchase", params=[
        ("currency", @caps_analytics.AnalyticsParamValue::Str("USD")),
      ]),
    )
    is Ok(_),
  )
  match hhost.flush_ga4_payload() {
    Ok(json) => assert_true(json.contains("purchase"))
    Err(e) => fail("headless flush_ga4_payload failed: \{e}")
  }

  // Non-headless on host: honest None / false / Err
  let prod = AndroidAnalyticsDriver::new(headless=false)
  let phost = @caps_analytics.AnalyticsHost::new(prod)
  assert_eq(phost.app_instance_id(), None)
  assert_false(phost.is_enabled())
  assert_false(phost.set_enabled(true))
  assert_false(
    phost.set_consent(@caps_analytics.AnalyticsConsent::all_granted()),
  )
  assert_true(
    phost.log_event(@caps_analytics.AnalyticsEvent::new("screen_view"))
    is Err(_),
  )
  assert_true(phost.flush_ga4_payload() is Err(_))
}

///|
test "Wave 5 AndroidShareDriver, AndroidAuthDriver, AndroidDeviceDriver headless + honest non-headless" {
  // Share headless + non-headless
  let sh_h = AndroidShareDriver::new(headless=true)
  let sh_host = @caps_share.ShareHost::new(sh_h)
  assert_true(sh_host.can_compose_mail())
  assert_true(sh_host.can_compose_message())
  assert_eq(
    sh_host.compose_mail(@caps_share.MailComposeSpec::new(to=["a@b.com"])),
    @caps_share.ComposeOutcome::Sent,
  )
  assert_true(
    sh_host.open_in_app_browser(
      @caps_share.InAppBrowserSpec::new("https://example.com"),
    )
    is Ok(_),
  )
  sh_h.deliver_inbound_share(
    @caps_share.SharedInboundItem::new(
      @caps_share.InboundShareKind::Url,
      url=Some("https://example.com/shared"),
    ),
  )
  assert_eq(sh_host.drain_inbound_shares().length(), 1)

  let sh_p = AndroidShareDriver::new(headless=false)
  let sh_phost = @caps_share.ShareHost::new(sh_p)
  assert_false(sh_phost.is_supported())
  assert_false(sh_phost.can_compose_mail())
  assert_false(sh_phost.can_compose_message())
  assert_true(
    sh_phost.compose_mail(@caps_share.MailComposeSpec::new(to=["a@b.com"]))
    is @caps_share.ComposeOutcome::Unavailable(_),
  )
  assert_true(
    sh_phost.compose_message(@caps_share.MessageComposeSpec::new(body="hi"))
    is @caps_share.ComposeOutcome::Unavailable(_),
  )
  assert_true(
    sh_phost.open_in_app_browser(
      @caps_share.InAppBrowserSpec::new("https://example.com"),
    )
    is Err(_),
  )
  assert_false(sh_phost.close_in_app_browser())

  // Auth Google Sign-In headless + non-headless
  let auth_h = @caps_auth.AuthHost::new(AndroidAuthDriver::new(headless=true))
  let g_req = @caps_auth.GoogleSignInRequest::new(
    @caps_auth.GoogleAuthClients::new(android_client_id=Some("cid.apps.google")),
  )
  let signed_in : Ref[Bool] = { val: false, }
  auth_h.sign_in_with_google(g_req, fn(res) {
    signed_in.val = res is @caps_auth.GoogleAuthResult::SignedIn(_)
  })
  assert_true(signed_in.val)
  assert_true(auth_h.sign_out_google() is Ok(_))

  let auth_p = @caps_auth.AuthHost::new(AndroidAuthDriver::new(headless=false))
  assert_false(auth_p.is_supported())
  let unavail : Ref[Bool] = { val: false, }
  auth_p.sign_in_with_google(g_req, fn(res) {
    unavail.val = res is @caps_auth.GoogleAuthResult::Unavailable(_)
  })
  assert_true(unavail.val)
  assert_true(auth_p.sign_out_google() is Err(_))

  // Device splash / system bars / screenshot guard / fold posture
  let dev_h = @caps_device.DeviceHost::new(
    AndroidDeviceDriver::new(headless=true),
  )
  assert_true(dev_h.hold_splash_screen())
  assert_true(dev_h.is_splash_held())
  assert_true(dev_h.hide_splash_screen())
  assert_false(dev_h.is_splash_held())
  assert_true(
    dev_h.set_system_bars(
      @caps_device.SystemBarsSpec::new(
        style=@caps_device.SystemBarStyle::DarkContent,
        hide_status_bar=true,
      ),
    ),
  )
  assert_true(dev_h.on_user_screenshot(fn(_) { () }) > 0)

  let dev_p = @caps_device.DeviceHost::new(
    AndroidDeviceDriver::new(headless=false),
  )
  assert_true(dev_p.hold_splash_screen())
  assert_true(dev_p.is_splash_held())
  assert_true(dev_p.hide_splash_screen())
  assert_false(dev_p.is_splash_held())
  assert_false(dev_p.set_system_bars(@caps_device.SystemBarsSpec::default()))
  assert_eq(dev_p.on_user_screenshot(fn(_) { () }), -1)
  assert_eq(dev_p.fold_info().posture, @caps_device.DevicePosture::Flat)
  assert_eq(dev_p.on_fold_change(fn(_) { () }), -1)
}

///|
test "Wave 5 android_cap_bundle mounts photos, imageedit, analytics, and NoopRecentDocsDriver" {
  let caps = AndroidCapBridge::new()
  let bundle = android_cap_bundle(caps, headless=true)
  assert_eq(
    bundle.photos.access_status(),
    @caps_photos.PhotoAccessStatus::Authorized,
  )
  assert_true(bundle.imageedit.is_native_codec_available())
  assert_true(bundle.analytics.app_instance_id() is Some(_))
  assert_false(bundle.recent_docs.is_supported())
}
