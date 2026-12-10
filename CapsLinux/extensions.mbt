///|
/// Platform implementation of `opraying/caps/Extensions` (LinuxExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxExtensionsDriver {
  priv headless : Bool
  priv base_dir : String
  priv fallback : @caps_extensions.MemoryExtensionsDriver
}

///|
/// Creates a `LinuxExtensionsDriver`.
pub fn LinuxExtensionsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
  base_dir~ : String? = None,
) -> LinuxExtensionsDriver {
  let root = match base_dir {
    Some(d) if d.trim().to_owned() != "" => d
    _ => linux_xdg_data_base(app_id)
  }
  {
    headless,
    base_dir: root,
    fallback: @caps_extensions.MemoryExtensionsDriver::new(available=true),
  }
}

///|
/// Returns the base XDG data directory for widgets, shortcuts, and asset packs.
pub fn LinuxExtensionsDriver::base_dir(self : LinuxExtensionsDriver) -> String {
  self.base_dir
}

///|
/// Computes the Linux widget timeline manifest path for `(kind, family)`.
pub fn LinuxExtensionsDriver::widget_timeline_path(
  self : LinuxExtensionsDriver,
  kind : String,
  family : @caps_extensions.WidgetFamily,
) -> String {
  let safe_kind = linux_sanitize_component(kind)
  "\{self.base_dir}/widgets/\{safe_kind}__\{family.key()}.json"
}

///|
/// Computes the XDG desktop quick-action shortcuts manifest path.
pub fn LinuxExtensionsDriver::shortcuts_manifest_path(
  self : LinuxExtensionsDriver,
) -> String {
  "\{self.base_dir}/shortcuts/actions.json"
}

///|
/// Computes the canonical Linux asset pack installation directory for `pack_id`.
pub fn LinuxExtensionsDriver::asset_pack_dir(
  self : LinuxExtensionsDriver,
  pack_id : String,
) -> String {
  let safe_id = linux_sanitize_component(pack_id)
  "\{self.base_dir}/asset_packs/\{safe_id}"
}

///|
/// Registers an in-memory asset pack for tests or headless hosts.
pub fn LinuxExtensionsDriver::register_asset_pack(
  self : LinuxExtensionsDriver,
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
pub fn LinuxExtensionsDriver::fallback(
  self : LinuxExtensionsDriver,
) -> @caps_extensions.MemoryExtensionsDriver {
  self.fallback
}

///|
fn linux_encode_widget_timeline_json(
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
fn linux_encode_shortcuts_json(
  items : Array[@caps_extensions.AppShortcutItem],
) -> String {
  let actions : Array[Json] = []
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
    actions.push(Json::object(obj))
  }
  let root : Map[String, Json] = Map([])
  root.set("format", Json::string("xdg-desktop-actions-v1"))
  root.set("actions", Json::array(actions))
  Json::object(root).stringify()
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn update_widget_timeline(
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
  if !linux_ecosystem_native_host() {
    return Err("Linux XDG widget timeline requires a Linux host")
  }
  let payload = linux_encode_widget_timeline_json(kind, family, entries)
  linux_fs_write_all(
    self.widget_timeline_path(kind, family),
    @utf8.encode(payload),
  )
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::reload_widgets(self.fallback, kind)
  } else {
    Err("Linux has no native desktop widget reload API")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn start_live_activity(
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
    Err("Linux does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn update_live_activity(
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
    Err("Linux does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn end_live_activity(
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
    Err("Linux does not support Live Activities")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn on_live_activity_token(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_live_activity_token(self.fallback, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn set_shortcuts(
  self,
  items,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_shortcuts(
      self.fallback,
      items,
    )
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux XDG desktop shortcuts require a Linux host")
  }
  let payload = linux_encode_shortcuts_json(items)
  linux_fs_write_all(self.shortcuts_manifest_path(), @utf8.encode(payload))
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn on_shortcut(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_shortcut(self.fallback, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn asset_pack_state(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::asset_pack_state(
      self.fallback,
      pack_id,
    )
  }
  if linux_ecosystem_native_host() {
    let dir = self.asset_pack_dir(pack_id)
    match linux_fs_stat(dir) {
      Some((true, _, _)) => @caps_extensions.AssetPackState::Installed(dir)
      _ => @caps_extensions.AssetPackState::NotInstalled
    }
  } else {
    @caps_extensions.AssetPackState::NotInstalled
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn request_asset_pack(
  self,
  pack_id,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::request_asset_pack(
      self.fallback,
      pack_id,
    )
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux XDG asset packs require a Linux host")
  }
  let dir = self.asset_pack_dir(pack_id)
  match linux_fs_stat(dir) {
    Some((true, _, _)) => Ok(@caps_extensions.AssetPackState::Installed(dir))
    _ => Err("asset pack '\{pack_id}' is not installed locally")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for LinuxExtensionsDriver with fn read_asset_pack_file(
  self,
  pack_id,
  rel_path,
) {
  if !linux_is_safe_rel_path(rel_path) {
    return Err("unsafe asset pack path: \{rel_path}")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::read_asset_pack_file(
      self.fallback,
      pack_id,
      rel_path,
    )
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux XDG asset packs require a Linux host")
  }
  let dir = self.asset_pack_dir(pack_id)
  let norm_rel = rel_path.replace_all(old="\\", new="/")
  linux_fs_read_all("\{dir}/\{norm_rel}")
}

// ---------------------------------------------------------------------------
// 4. LinuxRecorderDriver
// ---------------------------------------------------------------------------

///|
/// Linux crash-safe WAV audio recorder and offscreen video export driver.
///
/// Writes a 44-byte placeholder RIFF/WAVE header immediately on start,
/// streams PCM chunks, and repairs RIFF/`data` header lengths on stop or via
/// `repair_wav_file` after crash recovery.
