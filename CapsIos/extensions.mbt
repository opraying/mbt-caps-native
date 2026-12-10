///|
/// Platform implementation of `opraying/caps/Extensions` (IosExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosExtensionsDriver {
  headless : Bool
  app_group_id : String?
  storage_root_override : String?
  fallback : @caps_extensions.MemoryExtensionsDriver
  widget_timelines : Map[String, Array[@caps_extensions.WidgetTimelineEntry]]
  mut next_activity_seq : Int32
  live_activities : Map[String, @caps_extensions.LiveActivityState]
  token_listeners : Array[(String, String) -> Unit]
  mut shortcuts : Array[@caps_extensions.AppShortcutItem]
  shortcut_listeners : Array[(@caps_extensions.AppShortcutItem) -> Unit]
  asset_pack_states : Map[String, @caps_extensions.AssetPackState]
  asset_pack_dirs : Map[String, String]
  odr_requests : Map[String, @Foundation.NSBundleResourceRequest]
  mut watch_complications : Array[@caps_extensions.WatchComplicationEntry]
}

///|
pub fn IosExtensionsDriver::new(
  headless~ : Bool = false,
  app_group_id~ : String? = None,
  storage_root_override~ : String? = None,
) -> IosExtensionsDriver {
  {
    headless,
    app_group_id,
    storage_root_override,
    fallback: @caps_extensions.MemoryExtensionsDriver::new(),
    widget_timelines: Map([]),
    next_activity_seq: 0,
    live_activities: Map([]),
    token_listeners: [],
    shortcuts: [],
    shortcut_listeners: [],
    asset_pack_states: Map([]),
    asset_pack_dirs: Map([]),
    odr_requests: Map([]),
    watch_complications: [],
  }
}

///|
fn IosExtensionsDriver::is_native_active(self : IosExtensionsDriver) -> Bool {
  if self.headless {
    return false
  }
  self.storage_root_override is Some(_) || @UIKit.is_uikit_available()
}

///|
/// Resolves the App Group shared container root (falling back to a local temp
/// container when unsigned or running outside an App Group entitlement).
pub fn IosExtensionsDriver::container_root(
  self : IosExtensionsDriver,
) -> String {
  match self.storage_root_override {
    Some(dir) if dir.trim().to_owned() != "" =>
      return ios_store_trim_trailing_slash(dir)
    _ => ()
  }
  let group_id = match self.app_group_id {
    Some(gid) if gid.trim().to_owned() != "" => Some(gid)
    _ =>
      @Foundation.NSBundle::main_bundle()
      .bundle_identifier()
      .map(fn(bid) { "group.\{bid}" })
  }
  match group_id {
    Some(gid) =>
      match
        @Foundation.NSFileManager::default_manager().container_url_for_security_application_group_identifier(
          gid,
        ) {
        Some(url) =>
          match url.path() {
            Some(p) if p.length() > 0 => return ios_store_trim_trailing_slash(p)
            _ => ()
          }
        None => ()
      }
    None => ()
  }
  let tmp = ios_store_trim_trailing_slash(@Foundation.ns_temporary_directory())
  "\{tmp}/app-app-group-ios"
}

///|
/// Registers a local directory as an installed asset pack (useful for bundled
/// On-Demand Resources or tests).
pub fn IosExtensionsDriver::register_local_asset_pack(
  self : IosExtensionsDriver,
  pack_id : String,
  root_dir : String,
) -> Unit {
  let clean = ios_store_trim_trailing_slash(root_dir)
  self.asset_pack_dirs.set(pack_id, clean)
  self.asset_pack_states.set(
    pack_id,
    @caps_extensions.AssetPackState::Installed(clean),
  )
}

///|
/// Delivers a Live Activity push token from the native ActivityKit bridge.
pub fn IosExtensionsDriver::notify_live_activity_token(
  self : IosExtensionsDriver,
  activity_id : String,
  push_token : String,
) -> Bool {
  if self.headless {
    return self.fallback.simulate_live_activity_token(activity_id, push_token)
  }
  if !self.is_native_active() {
    return false
  }
  match self.live_activities.get(activity_id) {
    None => false
    Some(state) => {
      self.live_activities.set(activity_id, {
        ..state,
        push_token: Some(push_token),
      })
      for cb in self.token_listeners {
        cb(activity_id, push_token)
      }
      true
    }
  }
}

///|
/// Dispatches a user-selected App Shortcut event by identifier.
pub fn IosExtensionsDriver::dispatch_shortcut(
  self : IosExtensionsDriver,
  id : String,
) -> Bool {
  if self.headless {
    return self.fallback.simulate_shortcut(id)
  }
  if !self.is_native_active() {
    return false
  }
  for item in self.shortcuts {
    if item.id == id {
      for cb in self.shortcut_listeners {
        cb(item)
      }
      return true
    }
  }
  false
}

///|
fn IosExtensionsDriver::can_touch_background_assets_manager(
  self : IosExtensionsDriver,
) -> Bool {
  // `BADownloadManager::shared_manager` SIGKILLs a bare test runner without an
  // app bundle + App Group entitlement. Only touch it inside a bundled app.
  @BackgroundAssets.BADownloadManager::static_class() is Some(_) &&
  @Foundation.NSBundle::main_bundle().bundle_identifier() is Some(_) &&
  self.app_group_id is Some(_)
}

///|
fn IosExtensionsDriver::query_background_assets_state(
  self : IosExtensionsDriver,
  pack_id : String,
) -> @caps_extensions.AssetPackState? {
  if !self.can_touch_background_assets_manager() {
    return None
  }
  try {
    let mgr = @BackgroundAssets.BADownloadManager::shared_manager()
    let downloads = mgr.fetch_current_downloads()
    for dl in downloads.to_array() {
      if @BackgroundAssets.BADownload::identifier_available() &&
        @BackgroundAssets.BADownload::state_available() {
        let ident = dl.identifier()
        if ident == pack_id {
          let st = dl.state()
          let raw = @Objc2Runtime.enum_to_i64(st)
          if raw == @BackgroundAssets.BADownloadStateFinished {
            let dir = "\{self.container_root()}/asset-packs/\{pack_id}"
            return Some(@caps_extensions.AssetPackState::Installed(dir))
          } else if raw == @BackgroundAssets.BADownloadStateDownloading {
            return Some(@caps_extensions.AssetPackState::Downloading(0.0))
          } else if raw == @BackgroundAssets.BADownloadStateWaiting ||
            raw == @BackgroundAssets.BADownloadStateCreated {
            return Some(@caps_extensions.AssetPackState::Pending)
          } else if raw == @BackgroundAssets.BADownloadStateFailed {
            return Some(
              @caps_extensions.AssetPackState::Failed(
                "BackgroundAssets download failed for \{pack_id}",
              ),
            )
          }
        }
      }
    }
    None
  } catch {
    _ => None
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn update_widget_timeline(
  self,
  kind,
  family,
  entries,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::update_widget_timeline(
      self.fallback,
      kind,
      family,
      entries,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS widget timeline requires UIKit runtime or storage_root_override",
    )
  }
  if !ios_store_is_safe_segment(kind) {
    return Err("invalid widget kind: \{kind}")
  }
  let key = "\{kind}::\{family.key()}"
  self.widget_timelines.set(key, entries.copy())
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
  root.set("updated_at_ms", Json::number(ios_store_now_ms().to_double()))
  root.set("entries", Json::array(arr))
  let path = "\{self.container_root()}/app-widgets/\{kind}.json"
  ios_store_write_bytes_atomic(
    path,
    @utf8.encode(Json::object(root).stringify()),
  )
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::reload_widgets(
      self.fallback,
      kind,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS widget reload requires UIKit runtime or storage_root_override",
    )
  }
  let obj : Map[String, Json] = Map([])
  obj.set(
    "kind",
    match kind {
      Some(k) => Json::string(k)
      None => Json::null()
    },
  )
  obj.set("requested_at_ms", Json::number(ios_store_now_ms().to_double()))
  let path = "\{self.container_root()}/app-widgets/.reload.json"
  let write_res = ios_store_write_bytes_atomic(
    path,
    @utf8.encode(Json::object(obj).stringify()),
  )
  ignore(ios_reload_widget_center(kind))
  write_res
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn start_live_activity(
  self,
  kind,
  attributes_json,
  content_json,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::start_live_activity(
      self.fallback,
      kind,
      attributes_json,
      content_json,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS Live Activities require UIKit runtime or storage_root_override",
    )
  }
  if kind.trim().to_owned() == "" {
    return Err("live activity kind must not be empty")
  }
  self.next_activity_seq += 1
  let activity_id = "ios_la_\{self.next_activity_seq}"
  let state : @caps_extensions.LiveActivityState = {
    activity_id,
    push_token: None,
    payload_json: content_json,
    stale_date_ms: None,
  }
  let obj : Map[String, Json] = Map([])
  obj.set("activity_id", Json::string(activity_id))
  obj.set("kind", Json::string(kind))
  obj.set("status", Json::string("active"))
  obj.set("attributes_json", Json::string(attributes_json))
  obj.set("content_json", Json::string(content_json))
  obj.set("updated_at_ms", Json::number(ios_store_now_ms().to_double()))
  let path = "\{self.container_root()}/live-activities/\{activity_id}.json"
  match
    ios_store_write_bytes_atomic(
      path,
      @utf8.encode(Json::object(obj).stringify()),
    ) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.live_activities.set(activity_id, state)
  Ok(state)
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn update_live_activity(
  self,
  activity_id,
  content_json,
  alert_title,
  alert_body,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::update_live_activity(
      self.fallback,
      activity_id,
      content_json,
      alert_title,
      alert_body,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS Live Activities require UIKit runtime or storage_root_override",
    )
  }
  if !ios_store_is_safe_segment(activity_id) {
    return Err("invalid live activity id: \{activity_id}")
  }
  match self.live_activities.get(activity_id) {
    None => Err("unknown live activity: \{activity_id}")
    Some(state) => {
      let updated : @caps_extensions.LiveActivityState = {
        ..state,
        payload_json: content_json,
      }
      self.live_activities.set(activity_id, updated)
      let obj : Map[String, Json] = Map([])
      obj.set("activity_id", Json::string(activity_id))
      obj.set("status", Json::string("active"))
      obj.set("content_json", Json::string(content_json))
      obj.set(
        "alert_title",
        match alert_title {
          Some(s) => Json::string(s)
          None => Json::null()
        },
      )
      obj.set(
        "alert_body",
        match alert_body {
          Some(s) => Json::string(s)
          None => Json::null()
        },
      )
      obj.set("updated_at_ms", Json::number(ios_store_now_ms().to_double()))
      let path = "\{self.container_root()}/live-activities/\{activity_id}.json"
      ios_store_write_bytes_atomic(
        path,
        @utf8.encode(Json::object(obj).stringify()),
      )
    }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn end_live_activity(
  self,
  activity_id,
  final_content_json,
  dismissal_policy,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::end_live_activity(
      self.fallback,
      activity_id,
      final_content_json,
      dismissal_policy,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS Live Activities require UIKit runtime or storage_root_override",
    )
  }
  if !ios_store_is_safe_segment(activity_id) {
    return Err("invalid live activity id: \{activity_id}")
  }
  match self.live_activities.get(activity_id) {
    None => Err("unknown live activity: \{activity_id}")
    Some(state) => {
      ignore(self.live_activities.remove(activity_id))
      let payload = final_content_json.unwrap_or(state.payload_json)
      let obj : Map[String, Json] = Map([])
      obj.set("activity_id", Json::string(activity_id))
      obj.set("status", Json::string("ended"))
      obj.set("final_content_json", Json::string(payload))
      obj.set("dismissal_policy", ios_dismissal_policy_json(dismissal_policy))
      obj.set("ended_at_ms", Json::number(ios_store_now_ms().to_double()))
      let path = "\{self.container_root()}/live-activities/\{activity_id}.json"
      ios_store_write_bytes_atomic(
        path,
        @utf8.encode(Json::object(obj).stringify()),
      )
    }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn on_live_activity_token(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_live_activity_token(self.fallback, cb)
    return
  }
  self.token_listeners.push(cb)
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn set_shortcuts(
  self,
  items,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_shortcuts(
      self.fallback,
      items,
    )
  }
  if !self.is_native_active() {
    return Err(
      "iOS App Shortcuts require UIKit runtime or storage_root_override",
    )
  }
  for item in items {
    if item.id.trim().to_owned() == "" || item.title.trim().to_owned() == "" {
      return Err("shortcut id and title must not be empty")
    }
  }
  self.shortcuts = items.copy()
  if @UIKit.is_uikit_available() {
    match @UIKit.UIApplication::shared_application() {
      Some(app) => {
        let ui_items : Array[@UIKit.UIApplicationShortcutItem] = []
        for item in items {
          let ui_item = match item.subtitle {
            Some(sub) =>
              @UIKit.UIApplicationShortcutItem::alloc().init_with_type(
                item.id,
                localized_title=item.title,
                localized_subtitle=@Foundation.NSString::of(sub),
              )
            None =>
              @UIKit.UIApplicationShortcutItem::alloc().init_with_type_localized_title(
                item.id,
                item.title,
              )
          }
          ui_items.push(ui_item)
        }
        app.set_shortcut_items(
          Some(@Foundation.NSArrayOf::from_array(ui_items[:])),
        )
      }
      None => ()
    }
  }
  let arr : Array[Json] = []
  for item in items {
    let o : Map[String, Json] = Map([])
    o.set("id", Json::string(item.id))
    o.set("title", Json::string(item.title))
    o.set(
      "subtitle",
      match item.subtitle {
        Some(s) => Json::string(s)
        None => Json::null()
      },
    )
    o.set(
      "icon_name",
      match item.icon_name {
        Some(s) => Json::string(s)
        None => Json::null()
      },
    )
    o.set("user_info_json", Json::string(item.user_info_json))
    arr.push(Json::object(o))
  }
  let path = "\{self.container_root()}/app-shortcuts.json"
  ios_store_write_bytes_atomic(path, @utf8.encode(Json::array(arr).stringify()))
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn on_shortcut(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_shortcut(self.fallback, cb)
    return
  }
  self.shortcut_listeners.push(cb)
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn asset_pack_state(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::asset_pack_state(
      self.fallback,
      pack_id,
    )
  }
  if !self.is_native_active() {
    return @caps_extensions.AssetPackState::NotInstalled
  }
  if !ios_store_is_safe_segment(pack_id) {
    return @caps_extensions.AssetPackState::Failed(
      "invalid asset pack id: \{pack_id}",
    )
  }
  match self.query_background_assets_state(pack_id) {
    Some(state) => {
      self.asset_pack_states.set(pack_id, state)
      return state
    }
    None => ()
  }
  match self.asset_pack_states.get(pack_id) {
    Some(state) => return state
    None => ()
  }
  let local_dir = "\{self.container_root()}/asset-packs/\{pack_id}"
  if @Foundation.NSFileManager::default_manager().file_exists_at_path(local_dir) {
    let st = @caps_extensions.AssetPackState::Installed(local_dir)
    self.asset_pack_dirs.set(pack_id, local_dir)
    self.asset_pack_states.set(pack_id, st)
    return st
  }
  @caps_extensions.AssetPackState::NotInstalled
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn request_asset_pack(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::request_asset_pack(
      self.fallback,
      pack_id,
    )
  }
  if !self.is_native_active() {
    return Err("iOS asset packs require UIKit runtime or storage_root_override")
  }
  if !ios_store_is_safe_segment(pack_id) {
    return Err("invalid asset pack id: \{pack_id}")
  }
  match @caps_extensions.ExtensionsDriver::asset_pack_state(self, pack_id) {
    @caps_extensions.AssetPackState::Installed(_) as st => return Ok(st)
    @caps_extensions.AssetPackState::Downloading(_) as st => return Ok(st)
    _ => ()
  }
  // Try On-Demand Resources (`NSBundleResourceRequest`) when running inside a
  // real bundled app.
  if @Foundation.NSBundle::main_bundle().bundle_identifier() is Some(_) {
    let tags = @Foundation.NSSetOf::from_array([
      @Foundation.NSString::of(pack_id),
    ])
    let req = @Foundation.NSBundleResourceRequest::alloc().init_with_tags(tags)
    self.odr_requests.set(pack_id, req)
    self.asset_pack_states.set(
      pack_id,
      @caps_extensions.AssetPackState::Pending,
    )
    req.begin_accessing_resources(fn(opt_err) {
      match opt_err {
        Some(err) =>
          self.asset_pack_states.set(
            pack_id,
            @caps_extensions.AssetPackState::Failed("ODR error: \{err}"),
          )
        None => {
          let dir = "\{self.container_root()}/asset-packs/\{pack_id}"
          self.asset_pack_dirs.set(pack_id, dir)
          self.asset_pack_states.set(
            pack_id,
            @caps_extensions.AssetPackState::Installed(dir),
          )
        }
      }
    })
    return Ok(@caps_extensions.AssetPackState::Pending)
  }
  let dir = "\{self.container_root()}/asset-packs/\{pack_id}"
  if @Foundation.NSFileManager::default_manager().file_exists_at_path(dir) {
    let st = @caps_extensions.AssetPackState::Installed(dir)
    self.asset_pack_dirs.set(pack_id, dir)
    self.asset_pack_states.set(pack_id, st)
    Ok(st)
  } else {
    Err(
      "asset pack not found locally and BackgroundAssets/ODR unavailable: \{pack_id}",
    )
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn read_asset_pack_file(
  self,
  pack_id,
  rel_path,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::read_asset_pack_file(
      self.fallback,
      pack_id,
      rel_path,
    )
  }
  if !self.is_native_active() {
    return Err("iOS asset packs require UIKit runtime or storage_root_override")
  }
  if !ios_store_is_safe_segment(pack_id) {
    return Err("invalid asset pack id: \{pack_id}")
  }
  if !ios_store_is_safe_rel_path(rel_path) {
    return Err("unsafe asset pack relative path: \{rel_path}")
  }
  let root_dir = match
    @caps_extensions.ExtensionsDriver::asset_pack_state(self, pack_id) {
    @caps_extensions.AssetPackState::Installed(dir) => dir
    _ => return Err("asset pack not installed: \{pack_id}")
  }
  let full_path = "\{ios_store_trim_trailing_slash(root_dir)}/\{rel_path}"
  match @Foundation.NSData::data_with_contents_of_file(full_path) {
    Some(data) => Ok(data.to_bytes())
    None => Err("asset pack file not found: \{rel_path}")
  }
}

///|
/// Dynamically invokes `WidgetCenter` timeline reload via the ObjC runtime when
/// WidgetKit is loaded (returns `false` safely on macOS host or when WidgetKit
/// is not linked).
fn ios_reload_widget_center(kind : String?) -> Bool {
  let cls = match @Objc2Runtime.Class::lookup(b"WidgetCenter") {
    Some(c) => c
    None => return false
  }
  let shared_opt = match
    @Objc2Runtime.msg_send_id(
      cls,
      @Objc2Runtime.sel_register(b"sharedCenter"),
      @Objc2Runtime.Other,
    ) {
    Some(o) => Some(o)
    None =>
      @Objc2Runtime.msg_send_id(
        cls,
        @Objc2Runtime.sel_register(b"shared"),
        @Objc2Runtime.Other,
      )
  }
  let center = match shared_opt {
    Some(c) => c
    None => return false
  }
  match kind {
    Some(k) if k.trim().to_owned() != "" => {
      let sel_kind = @Objc2Runtime.sel_register(b"reloadTimelinesOfKind:")
      if @Objc2Runtime.object_responds_to_selector(center, sel_kind) {
        @Objc2Runtime.msg_send_void_id(
          center,
          sel_kind,
          @Foundation.NSString::of(k).as_object(),
        )
        return true
      }
    }
    _ => ()
  }
  let sel_all = @Objc2Runtime.sel_register(b"reloadAllTimelines")
  if @Objc2Runtime.object_responds_to_selector(center, sel_all) {
    @Objc2Runtime.msg_send_void(center, sel_all)
    return true
  }
  false
}

///|
/// Returns the currently stored iOS watch complication entries.
pub fn IosExtensionsDriver::watch_complications(
  self : IosExtensionsDriver,
) -> Array[@caps_extensions.WatchComplicationEntry] {
  if self.headless {
    return self.fallback.watch_complications()
  }
  self.watch_complications.copy()
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn is_watch_complications_supported(
  self,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::is_watch_complications_supported(
      self.fallback,
    )
  }
  self.is_native_active()
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn is_wear_tiles_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn is_watch_extensions_supported(
  self,
) {
  @caps_extensions.ExtensionsDriver::is_watch_complications_supported(self)
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn set_watch_complications(
  self,
  entries,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_watch_complications(
      self.fallback,
      entries,
    )
  }
  if !self.is_native_active() {
    return Err("iOS watch complications unavailable on non-iOS host")
  }
  let arr : Array[Json] = []
  for entry in entries {
    if entry.id.trim().to_owned() == "" {
      return Err("watch complication entry id must not be empty")
    }
    arr.push(entry.to_json())
  }
  let root : Map[String, Json] = Map([])
  root.set("updated_at_ms", Json::number(ios_store_now_ms().to_double()))
  root.set("entries", Json::array(arr))
  let path = "\{self.container_root()}/app-watch-complications/complications.json"
  match
    ios_store_write_bytes_atomic(
      path,
      @utf8.encode(Json::object(root).stringify()),
    ) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.watch_complications = entries.copy()
  ignore(ios_reload_widget_center(Some("app-watch-complications")))
  Ok(())
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn clear_watch_complications(
  self,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::clear_watch_complications(
      self.fallback,
    )
  }
  if !self.is_native_active() {
    return Err("iOS watch complications unavailable on non-iOS host")
  }
  let root : Map[String, Json] = Map([])
  root.set("updated_at_ms", Json::number(ios_store_now_ms().to_double()))
  root.set("entries", Json::array([]))
  let path = "\{self.container_root()}/app-watch-complications/complications.json"
  match
    ios_store_write_bytes_atomic(
      path,
      @utf8.encode(Json::object(root).stringify()),
    ) {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  self.watch_complications = []
  ignore(ios_reload_widget_center(Some("app-watch-complications")))
  Ok(())
}

///|
pub impl @caps_extensions.ExtensionsDriver for IosExtensionsDriver with fn set_wear_tile(
  self,
  spec,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_wear_tile(self.fallback, spec)
  }
  ignore(spec)
  Err("Wear OS tiles unsupported on iOS")
}

// ============================================================================
// 4. Recorder (Crash-Safe WAV Audio + Offscreen Video Export Session State)
// ============================================================================

///|
priv struct IosAudioRecordingSession {
  spec : @caps_recorder.AudioRecordingSpec
  started_at_ms : Int64
  raw_buffer : Array[Byte]
  mut last_flush_ms : Int64
}

///|
priv struct IosVideoExportSession {
  spec : @caps_recorder.VideoExportSpec
  mut frame_count : Int32
  mut audio_chunk_count : Int32
  mut total_video_bytes : Int64
  mut total_audio_bytes : Int64
  mut last_video_pts_ms : Int64
  mut max_pts_ms : Int64
  mut finished : Bool
}

///|
fn ios_validate_video_spec(spec : @caps_recorder.VideoExportSpec) -> String? {
  if spec.output_path.trim().to_owned() == "" {
    return Some("output_path must not be empty")
  }
  if spec.width <= 0 || spec.height <= 0 {
    return Some("video width and height must be positive")
  }
  if spec.fps <= 0 {
    return Some("video fps must be positive")
  }
  if spec.bitrate_kbps <= 0 {
    return Some("video bitrate_kbps must be positive")
  }
  match (spec.sample_rate, spec.channels) {
    (Some(sr), Some(ch)) =>
      if sr <= 0 || ch <= 0 || ch > 16 {
        return Some(
          "audio sample_rate and channels must be valid positive values",
        )
      }
    (Some(_), None) | (None, Some(_)) =>
      return Some("sample_rate and channels must both be set or both be None")
    (None, None) => ()
  }
  None
}

///|
/// iOS crash-safe WAV audio recorder (`@caps_recorder.build_wav_header` /
/// `repair_wav_header` with atomic file flushes) and offscreen video export
/// session state driver.
