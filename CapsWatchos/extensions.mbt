///|
/// Platform implementation of `opraying/caps/Extensions` (WatchOsExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsExtensionsDriver {
  app_group_id : String?
  storage_root_override : String?
  mut stored_complications : Array[@caps_extensions.WatchComplicationEntry]
  mut reload_count : Int32
}

///|
pub fn WatchOsExtensionsDriver::new(
  app_group_id~ : String? = None,
  storage_root_override~ : String? = None,
) -> WatchOsExtensionsDriver {
  {
    app_group_id,
    storage_root_override,
    stored_complications: [],
    reload_count: 0,
  }
}

///|
/// Resolves the watchOS App Group shared container root (falling back to a
/// process temporary directory when unsigned or running outside an App Group).
pub fn WatchOsExtensionsDriver::container_root(
  self : WatchOsExtensionsDriver,
) -> String {
  match self.storage_root_override {
    Some(dir) if dir.trim().to_owned() != "" =>
      return watchos_cc_trim_trailing_slash(dir)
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
            Some(p) if p.length() > 0 =>
              return watchos_cc_trim_trailing_slash(p)
            _ => ()
          }
        None => ()
      }
    None => ()
  }
  let tmp = watchos_cc_trim_trailing_slash(@Foundation.ns_temporary_directory())
  "\{tmp}/holt-app-group-watchos"
}

///|
/// Returns the persisted complications JSON path inside the App Group container.
pub fn WatchOsExtensionsDriver::complications_json_path(
  self : WatchOsExtensionsDriver,
) -> String {
  "\{self.container_root()}/app-watch-complications/complications.json"
}

///|
/// Returns the current snapshot of persisted watchOS complications.
pub fn WatchOsExtensionsDriver::complications(
  self : WatchOsExtensionsDriver,
) -> Array[@caps_extensions.WatchComplicationEntry] {
  self.stored_complications.copy()
}

///|
/// Returns the number of WidgetCenter reload requests issued.
pub fn WatchOsExtensionsDriver::reload_count(
  self : WatchOsExtensionsDriver,
) -> Int32 {
  self.reload_count
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn is_watch_complications_supported(
  _self,
) {
  true
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn is_wear_tiles_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn is_watch_extensions_supported(
  _self,
) {
  true
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn set_watch_complications(
  self,
  entries,
) {
  for entry in entries {
    if entry.id.trim().to_owned() == "" {
      return Err("watch complication entry id must not be empty")
    }
  }
  let json_entries : Array[Json] = entries.map(fn(e) { e.to_json() })
  let root : Map[String, Json] = Map([])
  root.set("platform", Json::string("watchos"))
  root.set("schema", Json::string("widgetkit-complications-v1"))
  root.set("updated_at_ms", Json::number(watchos_cc_now_ms().to_double()))
  root.set("complications", Json::array(json_entries))
  match
    watchos_cc_write_bytes_atomic(
      self.complications_json_path(),
      @utf8.encode(Json::object(root).stringify()),
    ) {
    Err(e) => Err(e)
    Ok(_) => {
      self.stored_complications = entries.copy()
      self.reload_count += 1
      ignore(watchos_reload_widget_center(None))
      Ok(())
    }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn clear_watch_complications(
  self,
) {
  let root : Map[String, Json] = Map([])
  root.set("platform", Json::string("watchos"))
  root.set("schema", Json::string("widgetkit-complications-v1"))
  root.set("updated_at_ms", Json::number(watchos_cc_now_ms().to_double()))
  root.set("complications", Json::array([]))
  match
    watchos_cc_write_bytes_atomic(
      self.complications_json_path(),
      @utf8.encode(Json::object(root).stringify()),
    ) {
    Err(e) => Err(e)
    Ok(_) => {
      self.stored_complications = []
      self.reload_count += 1
      ignore(watchos_reload_widget_center(None))
      Ok(())
    }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn set_wear_tile(
  _self,
  _spec,
) {
  Err("Wear OS tiles unsupported on watchOS")
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn update_widget_timeline(
  self,
  kind,
  family,
  entries,
) {
  if !watchos_cc_is_safe_segment(kind) {
    return Err("invalid widget kind: \{kind}")
  }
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
  root.set("updated_at_ms", Json::number(watchos_cc_now_ms().to_double()))
  root.set("entries", Json::array(arr))
  let path = "\{self.container_root()}/app-widgets/\{kind}.json"
  watchos_cc_write_bytes_atomic(
    path,
    @utf8.encode(Json::object(root).stringify()),
  )
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  let obj : Map[String, Json] = Map([])
  obj.set(
    "kind",
    match kind {
      Some(k) => Json::string(k)
      None => Json::null()
    },
  )
  obj.set("requested_at_ms", Json::number(watchos_cc_now_ms().to_double()))
  let path = "\{self.container_root()}/app-widgets/.reload.json"
  match
    watchos_cc_write_bytes_atomic(
      path,
      @utf8.encode(Json::object(obj).stringify()),
    ) {
    Err(e) => Err(e)
    Ok(_) => {
      self.reload_count += 1
      ignore(watchos_reload_widget_center(kind))
      Ok(())
    }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn start_live_activity(
  _self,
  _kind,
  _attributes_json,
  _content_json,
) {
  Err(
    "ActivityKit Live Activities are initiated on iOS; unsupported on watchOS",
  )
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn update_live_activity(
  _self,
  _activity_id,
  _content_json,
  _alert_title,
  _alert_body,
) {
  Err("ActivityKit Live Activities are unsupported on watchOS")
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn end_live_activity(
  _self,
  _activity_id,
  _final_content_json,
  _dismissal_policy,
) {
  Err("ActivityKit Live Activities are unsupported on watchOS")
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn set_shortcuts(
  _self,
  _items,
) {
  Err("Home Screen app shortcuts are unsupported on watchOS")
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn asset_pack_state(
  _self,
  _pack_id,
) {
  @caps_extensions.AssetPackState::NotInstalled
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn request_asset_pack(
  _self,
  _pack_id,
) {
  Err("BackgroundAssets asset packs are unsupported on watchOS")
}

///|
pub impl @caps_extensions.ExtensionsDriver for WatchOsExtensionsDriver with fn read_asset_pack_file(
  _self,
  _pack_id,
  _rel_path,
) {
  Err("BackgroundAssets asset packs are unsupported on watchOS")
}
