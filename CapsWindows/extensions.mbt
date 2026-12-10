///|
/// Platform implementation of `opraying/caps/Extensions` (WindowsExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsExtensionsDriver {
  priv headless : Bool
  priv base_dir : String
  priv fallback : @caps_extensions.MemoryExtensionsDriver
}

///|
/// Creates a `WindowsExtensionsDriver`.
pub fn WindowsExtensionsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
  base_dir~ : String? = None,
) -> WindowsExtensionsDriver {
  let root = match base_dir {
    Some(d) if d.trim().to_owned() != "" => d
    _ => win_local_app_data_dir(app_id)
  }
  {
    headless,
    base_dir: root,
    fallback: @caps_extensions.MemoryExtensionsDriver::new(available=true),
  }
}

///|
/// Returns the base directory used for Windows widgets, JumpList manifests, and asset packs.
pub fn WindowsExtensionsDriver::base_dir(
  self : WindowsExtensionsDriver,
) -> String {
  self.base_dir
}

///|
/// Computes the canonical Windows widget timeline manifest path for `(kind, family)`.
pub fn WindowsExtensionsDriver::widget_timeline_path(
  self : WindowsExtensionsDriver,
  kind : String,
  family : @caps_extensions.WidgetFamily,
) -> String {
  let safe_kind = win_sanitize_path_component(kind)
  "\{self.base_dir}\\widgets\\\{safe_kind}__\{family.key()}.json"
}

///|
/// Computes the Windows Taskbar JumpList shortcut manifest path.
pub fn WindowsExtensionsDriver::jumplist_manifest_path(
  self : WindowsExtensionsDriver,
) -> String {
  "\{self.base_dir}\\jumplist\\shortcuts.json"
}

///|
/// Computes the canonical Windows asset pack installation directory for `pack_id`.
pub fn WindowsExtensionsDriver::asset_pack_dir(
  self : WindowsExtensionsDriver,
  pack_id : String,
) -> String {
  let safe_id = win_sanitize_path_component(pack_id)
  "\{self.base_dir}\\asset_packs\\\{safe_id}"
}

///|
/// Registers an in-memory asset pack for tests or headless hosts.
pub fn WindowsExtensionsDriver::register_asset_pack(
  self : WindowsExtensionsDriver,
  pack_id : String,
  files : Map[String, Bytes],
  initially_installed~ : Bool = false,
) -> Unit {
  self.fallback.register_asset_pack(
    pack_id,
    self.asset_pack_dir(pack_id),
    files,
    initially_installed~,
  )
}

///|
/// Access the underlying `MemoryExtensionsDriver` for inspection and test simulation.
pub fn WindowsExtensionsDriver::fallback(
  self : WindowsExtensionsDriver,
) -> @caps_extensions.MemoryExtensionsDriver {
  self.fallback
}

///|
fn win_encode_widget_timeline_json(
  kind : String,
  family : @caps_extensions.WidgetFamily,
  entries : Array[@caps_extensions.WidgetTimelineEntry],
) -> String {
  let arr : Array[Json] = []
  for entry in entries {
    let item : Map[String, Json] = Map([])
    item.set("timestamp_ms", Json::number(entry.timestamp_ms.to_double()))
    item.set("payload_json", Json::string(entry.payload_json))
    arr.push(Json::object(item))
  }
  let root : Map[String, Json] = Map([])
  root.set("kind", Json::string(kind))
  root.set("family", Json::string(family.key()))
  root.set("entries", Json::array(arr))
  Json::object(root).stringify()
}

///|
fn win_encode_jumplist_json(
  items : Array[@caps_extensions.AppShortcutItem],
) -> String {
  let tasks : Array[Json] = []
  for item in items {
    let obj : Map[String, Json] = Map([])
    obj.set("id", Json::string(item.id))
    obj.set("title", Json::string(item.title))
    obj.set(
      "subtitle",
      match item.subtitle {
        Some(s) => Json::string(s)
        None => Json::null()
      },
    )
    obj.set(
      "icon_name",
      match item.icon_name {
        Some(ic) => Json::string(ic)
        None => Json::null()
      },
    )
    obj.set("user_info_json", Json::string(item.user_info_json))
    tasks.push(Json::object(obj))
  }
  let root : Map[String, Json] = Map([])
  root.set("format", Json::string("windows-jumplist-v1"))
  root.set("tasks", Json::array(tasks))
  Json::object(root).stringify()
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn update_widget_timeline(
  self,
  kind,
  family,
  entries,
) {
  if kind.trim().to_owned() == "" {
    return Err("widget kind must not be empty")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::update_widget_timeline(
      self.fallback,
      kind,
      family,
      entries,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows widget timeline requires Windows runtime")
  }
  let payload = win_encode_widget_timeline_json(kind, family, entries)
  win_fs_write_all(
    self.widget_timeline_path(kind, family),
    @utf8.encode(payload),
  )
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::reload_widgets(self.fallback, kind)
  } else {
    Err("Windows widget board reload API is not yet bound")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn start_live_activity(
  self,
  kind,
  attributes_json,
  content_json,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::start_live_activity(
      self.fallback,
      kind,
      attributes_json,
      content_json,
    )
  } else {
    Err("Windows does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn update_live_activity(
  self,
  activity_id,
  content_json,
  alert_title,
  alert_body,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::update_live_activity(
      self.fallback,
      activity_id,
      content_json,
      alert_title,
      alert_body,
    )
  } else {
    Err("Windows does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn end_live_activity(
  self,
  activity_id,
  final_content_json,
  dismissal_policy,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::end_live_activity(
      self.fallback,
      activity_id,
      final_content_json,
      dismissal_policy,
    )
  } else {
    Err("Windows does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn on_live_activity_token(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_live_activity_token(self.fallback, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn set_shortcuts(
  self,
  items,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_shortcuts(
      self.fallback,
      items,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows JumpList shortcuts require Windows runtime")
  }
  let payload = win_encode_jumplist_json(items)
  win_fs_write_all(self.jumplist_manifest_path(), @utf8.encode(payload))
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn on_shortcut(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_shortcut(self.fallback, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn asset_pack_state(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::asset_pack_state(
      self.fallback,
      pack_id,
    )
  }
  if win_desktop_supported() {
    let dir = self.asset_pack_dir(pack_id)
    match win_fs_stat(dir) {
      Some((true, _, _)) => @caps_extensions.AssetPackState::Installed(dir)
      _ => @caps_extensions.AssetPackState::NotInstalled
    }
  } else {
    @caps_extensions.AssetPackState::NotInstalled
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn request_asset_pack(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::request_asset_pack(
      self.fallback,
      pack_id,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows Store asset packs require Windows runtime")
  }
  let dir = self.asset_pack_dir(pack_id)
  match win_fs_stat(dir) {
    Some((true, _, _)) => Ok(@caps_extensions.AssetPackState::Installed(dir))
    _ => Err("asset pack '\{pack_id}' is not installed locally")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for WindowsExtensionsDriver with fn read_asset_pack_file(
  self,
  pack_id,
  rel_path,
) {
  if !win_is_safe_rel_path(rel_path) {
    return Err("unsafe asset pack path: \{rel_path}")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::read_asset_pack_file(
      self.fallback,
      pack_id,
      rel_path,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows Store asset packs require Windows runtime")
  }
  let dir = self.asset_pack_dir(pack_id)
  let norm_rel = rel_path.replace_all(old="/", new="\\")
  win_fs_read_all("\{dir}\\\{norm_rel}")
}

// ---------------------------------------------------------------------------
// 4. WindowsRecorderDriver
// ---------------------------------------------------------------------------

///|
/// Windows crash-safe WAV audio recorder and offscreen video export driver.
///
/// Writes a 44-byte placeholder RIFF/WAVE header immediately on start,
/// incrementally appends PCM samples, and repairs the RIFF + `data` chunk
/// lengths on stop (or during crash recovery via `repair_wav_file`).
