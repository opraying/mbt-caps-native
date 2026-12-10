///|
/// Platform implementation of `opraying/caps/Analytics` (WindowsAnalyticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsAnalyticsDriver {
  priv headless : Bool
  priv state_dir : String
  priv state_path : String
  priv mut instance_id : String
  priv mut enabled : Bool
  priv mut current_consent : @caps_analytics.AnalyticsConsent
  priv mut current_user_id : String?
  priv user_props : Map[String, String]
  priv default_params : Map[String, @caps_analytics.AnalyticsParamValue]
  priv pending : Array[@caps_analytics.AnalyticsEvent]
  priv fallback : @caps_analytics.MemoryAnalyticsDriver
}

///|
pub fn WindowsAnalyticsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
  state_dir~ : String? = None,
) -> WindowsAnalyticsDriver {
  let eff_dir = match state_dir {
    Some(d) if d != "" => d
    _ => win_analytics_state_dir(app_id)
  }
  let state_path = win_media_join_path(eff_dir, "analytics.json")
  let drv : WindowsAnalyticsDriver = {
    headless,
    state_dir: eff_dir,
    state_path,
    instance_id: win_analytics_random_id(),
    enabled: true,
    current_consent: @caps_analytics.AnalyticsConsent::all_granted(),
    current_user_id: None,
    user_props: Map([]),
    default_params: Map([]),
    pending: [],
    fallback: @caps_analytics.MemoryAnalyticsDriver::new(),
  }
  if !headless && win_desktop_supported() {
    drv.load_state()
  }
  drv
}

///|
pub fn WindowsAnalyticsDriver::fallback(
  self : WindowsAnalyticsDriver,
) -> @caps_analytics.MemoryAnalyticsDriver {
  self.fallback
}

///|
pub fn WindowsAnalyticsDriver::state_path(
  self : WindowsAnalyticsDriver,
) -> String {
  self.state_path
}

///|
fn WindowsAnalyticsDriver::load_state(self : WindowsAnalyticsDriver) -> Unit {
  let raw = match win_fs_read_all(self.state_path) {
    Ok(b) => b
    Err(_) => return
  }
  let text = @utf8.decode(raw) catch { _ => return }
  let parsed = @json.parse(text) catch { _ => return }
  match parsed {
    Json::Object(obj) => {
      match obj.get("app_instance_id") {
        Some(Json::String(s)) if s != "" => self.instance_id = s
        _ => ()
      }
      match obj.get("enabled") {
        Some(Json::True) => self.enabled = true
        Some(Json::False) => self.enabled = false
        _ => ()
      }
      match obj.get("user_id") {
        Some(Json::String(u)) if u != "" => self.current_user_id = Some(u)
        _ => ()
      }
      match obj.get("consent") {
        Some(Json::Object(cobj)) => {
          let parse_cs = fn(k : String) -> @caps_analytics.ConsentState {
            match cobj.get(k) {
              Some(Json::String(v)) =>
                @caps_analytics.ConsentState::from_wire_name(v).unwrap_or(
                  @caps_analytics.ConsentState::Granted,
                )
              _ => @caps_analytics.ConsentState::Granted
            }
          }
          self.current_consent = {
            analytics_storage: parse_cs("analytics_storage"),
            ad_storage: parse_cs("ad_storage"),
            ad_user_data: parse_cs("ad_user_data"),
            ad_personalization: parse_cs("ad_personalization"),
          }
        }
        _ => ()
      }
    }
    _ => ()
  }
}

///|
fn WindowsAnalyticsDriver::save_state(self : WindowsAnalyticsDriver) -> Unit {
  if self.headless || !win_desktop_supported() {
    return
  }
  ignore(win_fs_ensure_dir(self.state_dir))
  let obj : Map[String, Json] = Map([
    ("app_instance_id", Json::string(self.instance_id)),
    ("enabled", Json::boolean(self.enabled)),
    ("consent", self.current_consent.to_json()),
  ])
  match self.current_user_id {
    Some(u) => obj.set("user_id", Json::string(u))
    None => obj.set("user_id", Json::null())
  }
  ignore(
    win_fs_write_all(
      self.state_path,
      @utf8.encode(Json::object(obj).stringify()),
    ),
  )
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn log_event(
  self,
  event,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::log_event(self.fallback, event)
  }
  match @caps_analytics.validate_analytics_event(event) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !self.enabled ||
    self.current_consent.analytics_storage ==
    @caps_analytics.ConsentState::Denied {
    return Ok(())
  }
  let merged : Array[(String, @caps_analytics.AnalyticsParamValue)] = []
  let seen : Map[String, Bool] = Map([])
  for p in event.params {
    merged.push(p)
    seen.set(p.0, true)
  }
  for k, v in self.default_params {
    if seen.get(k) is None {
      merged.push((k, v))
    }
  }
  self.pending.push({ ..event, params: merged, })
  Ok(())
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn set_user_id(
  self,
  user_id,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_user_id(self.fallback, user_id)
  }
  self.current_user_id = user_id
  self.save_state()
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_user_property(
      self.fallback,
      name,
      value,
    )
  }
  match value {
    Some(v) => self.user_props.set(name, v)
    None => self.user_props.remove(name)
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn set_default_param(
  self,
  name,
  value,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_default_param(
      self.fallback,
      name,
      value,
    )
  }
  match value {
    Some(v) => self.default_params.set(name, v)
    None => self.default_params.remove(name)
  }
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_enabled(self.fallback, enabled)
  }
  self.enabled = enabled
  self.save_state()
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn is_enabled(
  self,
) {
  if self.headless {
    @caps_analytics.AnalyticsDriver::is_enabled(self.fallback)
  } else {
    self.enabled
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::set_consent(self.fallback, consent)
  }
  self.current_consent = consent
  self.save_state()
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn consent(
  self,
) {
  if self.headless {
    @caps_analytics.AnalyticsDriver::consent(self.fallback)
  } else {
    self.current_consent
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn app_instance_id(
  self,
) {
  if self.headless {
    @caps_analytics.AnalyticsDriver::app_instance_id(self.fallback)
  } else {
    Some(self.instance_id)
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn reset(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::reset(self.fallback)
  }
  self.instance_id = win_analytics_random_id()
  self.current_user_id = None
  self.user_props.clear()
  self.default_params.clear()
  self.pending.clear()
  self.save_state()
  true
}

///|
pub impl @caps_analytics.AnalyticsDriver for WindowsAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  if self.headless {
    return @caps_analytics.AnalyticsDriver::flush_ga4_payload(self.fallback)
  }
  let props : Array[(String, String)] = []
  for k, v in self.user_props {
    props.push((k, v))
  }
  let batch = self.pending.copy()
  self.pending.clear()
  Ok(
    @caps_analytics.build_ga4_mp_payload_json(
      self.instance_id,
      self.current_user_id,
      props,
      batch,
    ),
  )
}

// ---------------------------------------------------------------------------
// 4. WindowsRecentDocsDriver
// ---------------------------------------------------------------------------

///|
fn win_roaming_recent_dir() -> String? {
  if win_desktop_supported() {
    let kf : String? = Some(
      @Shlobj_core.known_folder_path(@Knownfolders.folderid_roaming_app_data()),
    ) catch {
      _ => None
    }
    match kf {
      Some(base) if base != "" =>
        return Some(win_media_join_path(base, "Microsoft\\Windows\\Recent"))
      _ => ()
    }
  }
  match @env.get_env_var("APPDATA") {
    Some(base) if base != "" =>
      Some(win_media_join_path(base, "Microsoft\\Windows\\Recent"))
    _ => None
  }
}

///|
/// Windows recent-documents driver.
/// `SHAddToRecentDocs` is not currently bound in `opraying/win32/{Shellapi,Shlobj_core}`,
/// so non-headless mode persists app recent-doc history under
/// `%LOCALAPPDATA%\<app_id>\recent_docs.json`, also enumerates
/// `%APPDATA%\Microsoft\Windows\Recent` via `@Fileapi.read_dir`, and performs
/// an explicit `win_desktop_supported()` availability check.
/// In-memory list is ONLY used when `headless == true`.
