///|
/// Platform implementation of `opraying/caps/Device` (TvOsDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
pub struct TvOsDeviceDriver {
  priv headless : Bool
  priv mem : @caps_device.MemoryDeviceDriver?
  priv mut splash_held : Bool
  priv mut idle_timer_disabled_state : Bool
}

///|
pub fn TvOsDeviceDriver::new(headless~ : Bool = false) -> TvOsDeviceDriver {
  let mem = if headless {
    let m = @caps_device.MemoryDeviceDriver::new(
      supports_alternate_icons=false,
      brightness=1.0,
      pointer_lock_supported=false,
    )
    m.set_form_factor(@caps_device.DeviceFormFactor::Tv)
    m.set_safe_area_insets(tvos_overscan_safe_area_insets())
    Some(m)
  } else {
    None
  }
  { headless, mem, splash_held: false, idle_timer_disabled_state: false, }
}

///|
/// Queries `UIScreen.mainScreen` bounds/scale when UIKit is present on tvOS,
/// otherwise returns the standard 1920x1080@1x Apple TV viewport.
pub fn TvOsDeviceDriver::screen_info(
  self : TvOsDeviceDriver,
) -> (Double, Double, Double) {
  ignore(self)
  if is_uikit_available() {
    let scr = @UIKit.UIScreen::main_screen()
    let b = scr.bounds()
    let sc = scr.scale()
    (
      if b.size.width > 0.0 {
        b.size.width
      } else {
        1920.0
      },
      if b.size.height > 0.0 {
        b.size.height
      } else {
        1080.0
      },
      if sc > 0.0 {
        sc
      } else {
        1.0
      },
    )
  } else {
    (1920.0, 1080.0, 1.0)
  }
}

///|
/// Controls `UIApplication.sharedApplication.idleTimerDisabled` on tvOS.
pub fn TvOsDeviceDriver::set_idle_timer_disabled(
  self : TvOsDeviceDriver,
  disabled : Bool,
) -> Bool {
  self.idle_timer_disabled_state = disabled
  if !self.headless && is_uikit_available() {
    match @UIKit.UIApplication::shared_application() {
      Some(app) => {
        app.set_idle_timer_disabled(disabled)
        true
      }
      None => false
    }
  } else {
    true
  }
}

///|
pub fn TvOsDeviceDriver::is_idle_timer_disabled(
  self : TvOsDeviceDriver,
) -> Bool {
  if !self.headless && is_uikit_available() {
    match @UIKit.UIApplication::shared_application() {
      Some(app) => app.is_idle_timer_disabled()
      None => self.idle_timer_disabled_state
    }
  } else {
    self.idle_timer_disabled_state
  }
}

///|
fn tvos_volume_value(path : String, key : String?) -> Int64? {
  match key {
    None => None
    Some(k) =>
      match @Foundation.NSURL::file_path(path).resource_value(k) {
        Some(obj) =>
          match @Objc2Runtime.cast(obj) {
            Some(n) => Some((n : @Foundation.NSNumber).as_i64())
            None => None
          }
        None => None
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn form_factor(
  _self,
) {
  @caps_device.DeviceFormFactor::Tv
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn safe_area_insets(
  _self,
) {
  tvos_overscan_safe_area_insets()
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn fold_info(_self) {
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn ambient_state(
  _self,
) {
  @caps_device.AmbientDisplayState::inactive()
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn supports_alternate_icons(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn current_app_icon(
  _self,
) {
  None
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn set_app_icon(
  _self,
  _name,
) {
  Err("tvOS does not support alternate app icons")
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn brightness(
  _self,
) {
  1.0
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn set_brightness(
  _self,
  _value,
) {
  // TV display brightness is hardware-controlled; UIScreen.brightness is absent on tvOS.
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::capture_screen_png(m, target)
    None => Err("tvOS does not support arbitrary screen capture")
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn push_orientation_lock(
  _self,
  _scope,
  _lock,
) {
  // Apple TV displays are fixed 16:9 landscape.
  @caps_device.OrientationLock::Landscape
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn pop_orientation_lock(
  _self,
  _scope,
) {
  @caps_device.OrientationLock::Landscape
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn effective_orientation_lock(
  _self,
) {
  @caps_device.OrientationLock::Landscape
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn set_deferred_system_gestures(
  _self,
  _edges,
  _rects,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn set_pointer_lock(
  _self,
  _locked,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn is_pointer_locked(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn install_provenance(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::install_provenance(m)
    None => {
      let bundle = @Foundation.NSBundle::main_bundle()
      let source = match bundle.app_store_receipt_url() {
        Some(url) =>
          match url.path() {
            Some(p) if p.contains("sandboxReceipt") =>
              @caps_device.InstallSourceKind::TestFlight
            _ => @caps_device.InstallSourceKind::AppStore
          }
        None => @caps_device.InstallSourceKind::Development
      }
      @caps_device.InstallProvenance::new(
        source~,
        installer_package=bundle.bundle_identifier(),
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn disk_space(self) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::disk_space(m)
    None => {
      let caches = tvos_caches_dir()
      let total = tvos_volume_value(
        caches,
        @Foundation.nsurl_volume_total_capacity_key(),
      ).unwrap_or(0L)
      let available = tvos_volume_value(
        caches,
        @Foundation.nsurl_volume_available_capacity_for_important_usage_key(),
      ).unwrap_or(0L)
      let opportunistic = tvos_volume_value(
        caches,
        @Foundation.nsurl_volume_available_capacity_for_opportunistic_usage_key(),
      ).unwrap_or(0L)
      @caps_device.DiskSpaceInfo::new(
        total_bytes=total,
        available_bytes=available,
        opportunistic_bytes=opportunistic,
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn device_identity(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::device_identity(m)
    None =>
      if is_uikit_available() {
        let dev = @UIKit.UIDevice::current_device()
        @caps_device.DeviceIdentity::new(
          device_name=dev.name(),
          device_model=dev.model(),
          os_version=dev.system_version(),
        )
      } else {
        let model = @Foundation.sysctl_string("hw.model").unwrap_or("AppleTV")
        let host = @Darwin.host_name().unwrap_or("Apple TV")
        let os = @Foundation.NSProcessInfo::process_info().operating_system_version_string()
        @caps_device.DeviceIdentity::new(
          device_name=host,
          device_model=model,
          os_version=os,
        )
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn open_app_settings(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::open_app_settings(m)
    None =>
      if is_uikit_available() {
        match
          (
            @UIKit.UIApplication::shared_application(),
            @UIKit.ui_application_open_settings_url_string(),
          ) {
          (Some(app), Some(s)) =>
            match @Foundation.NSURL::parse(s) {
              Some(_) => app.open_settings()
              None => false
            }
          _ => false
        }
      } else {
        false
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn hold_splash_screen(
  self,
) {
  self.splash_held = true
  true
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn hide_splash_screen(
  self,
) {
  self.splash_held = false
  true
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn is_splash_held(
  self,
) {
  self.splash_held
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn set_system_bars(
  _self,
  _spec,
) {
  // Honest no-op: tvOS has no status bar or system navigation bar.
  false
}

///|
pub impl @caps_device.DeviceDriver for TvOsDeviceDriver with fn system_bars(
  _self,
) {
  @caps_device.SystemBarsSpec::default()
}

// ============================================================================
// 2. TvOsAuthDriver (`AuthenticationServices` SIWA + Google TV Device-Code flow)
// ============================================================================

///|
const TVOS_GOOGLE_DEVICE_CODE_ENDPOINT : String = "https://oauth2.googleapis.com/device/code"

///|
const TVOS_GOOGLE_TOKEN_ENDPOINT : String = "https://oauth2.googleapis.com/token"

///|
const TVOS_NO_BROWSER_GOOGLE_MSG : String = "tvOS has no web browser; use Google TV Device-Code flow"

///|
fn tvos_form_encode_component(s : String) -> String {
  @caps_share.percent_encode_rfc3986(s)
}

///|
/// Builds the `application/x-www-form-urlencoded` body for RFC 8628 Google TV
/// OAuth 2.0 Device Authorization Grant (`https://oauth2.googleapis.com/device/code`).
pub fn build_google_device_code_request_body(
  client_id : String,
  scopes : Array[String],
) -> String {
  let effective_scopes = if scopes.is_empty() {
    "openid email profile"
  } else {
    scopes.join(" ")
  }
  "client_id=" +
  tvos_form_encode_component(client_id) +
  "&scope=" +
  tvos_form_encode_component(effective_scopes)
}

///|
/// Parses the JSON response from `https://oauth2.googleapis.com/device/code`
/// into `(device_code, DeviceCodePrompt)`.
pub fn parse_google_device_code_prompt(
  json_str : String,
) -> Result[(String, @caps_auth.DeviceCodePrompt), String] {
  let parsed : Result[Json, _] = Ok(@json.parse(json_str)) catch { e => Err(e) }
  match parsed {
    Err(_) => Err("invalid JSON from Google Device-Code endpoint")
    Ok(Object(map)) => {
      let device_code = match map.get("device_code") {
        Some(String(s)) if s != "" => s
        _ => return Err("missing device_code in Google Device-Code response")
      }
      let user_code = match map.get("user_code") {
        Some(String(s)) if s != "" => s
        _ => return Err("missing user_code in Google Device-Code response")
      }
      let verification_uri = match map.get("verification_url") {
        Some(String(s)) if s != "" => s
        _ =>
          match map.get("verification_uri") {
            Some(String(s)) if s != "" => s
            _ => "https://www.google.com/device"
          }
      }
      let expires_in_sec = match map.get("expires_in") {
        Some(Number(n, ..)) => n.to_int()
        _ => 1800
      }
      let interval_sec = match map.get("interval") {
        Some(Number(n, ..)) => n.to_int()
        _ => 5
      }
      Ok(
        (
          device_code,
          { user_code, verification_uri, expires_in_sec, interval_sec, },
        ),
      )
    }
    Ok(_) => Err("expected JSON object from Google Device-Code endpoint")
  }
}

///|
