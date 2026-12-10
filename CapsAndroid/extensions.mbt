///|
/// Platform implementation of `opraying/caps/Extensions` (AndroidExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidExtensionsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_extensions.MemoryExtensionsDriver
  priv widget_prefs_name : String
  priv widget_payloads : Map[String, String]
  priv mut asset_packs_root : String?
  priv mut watch_complications : Array[@caps_extensions.WatchComplicationEntry]
  priv wear_tiles : Map[String, @caps_extensions.WearTileSpec]
  priv mut complication_service_class : String?
  priv mut tile_service_class : String?
}

///|
pub fn AndroidExtensionsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
  widget_prefs_name~ : String = "caps_app_widgets",
  asset_packs_root~ : String? = None,
) -> AndroidExtensionsDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_extensions.MemoryExtensionsDriver::new(available=true),
    widget_prefs_name,
    widget_payloads: Map([]),
    asset_packs_root,
    watch_complications: [],
    wear_tiles: Map([]),
    complication_service_class: None,
    tile_service_class: None,
  }
}

///|
/// Configures the Wear OS `ComplicationDataSourceService` class name triggered
/// by `set_watch_complications` / `clear_watch_complications`.
pub fn AndroidExtensionsDriver::set_complication_service_class(
  self : AndroidExtensionsDriver,
  class_name : String?,
) -> Unit {
  self.complication_service_class = class_name
}

///|
/// Configures the Wear OS `TileService` class name triggered by `set_wear_tile`.
pub fn AndroidExtensionsDriver::set_tile_service_class(
  self : AndroidExtensionsDriver,
  class_name : String?,
) -> Unit {
  self.tile_service_class = class_name
}

///|
/// Returns the currently persisted Wear OS complication entries.
pub fn AndroidExtensionsDriver::watch_complications(
  self : AndroidExtensionsDriver,
) -> Array[@caps_extensions.WatchComplicationEntry] {
  if self.headless {
    return self.mem.watch_complications()
  }
  self.watch_complications.copy()
}

///|
/// Returns the persisted Wear OS Tile spec for `id`, if any.
pub fn AndroidExtensionsDriver::wear_tile(
  self : AndroidExtensionsDriver,
  id : String,
) -> @caps_extensions.WearTileSpec? {
  if self.headless {
    return self.mem.wear_tile(id)
  }
  self.wear_tiles.get(id)
}

///|
/// Sets a custom root directory for Play Asset Delivery packs on Android.
pub fn AndroidExtensionsDriver::set_asset_packs_root(
  self : AndroidExtensionsDriver,
  root : String?,
) -> Unit {
  self.asset_packs_root = root
}

///|
/// Returns the serialized shared JSON payload stored for an AppWidget timeline.
pub fn AndroidExtensionsDriver::widget_timeline_json(
  self : AndroidExtensionsDriver,
  kind : String,
  family : @caps_extensions.WidgetFamily,
) -> String? {
  let key = widget_store_key(kind, family)
  match self.widget_payloads.get(key) {
    Some(v) => Some(v)
    None =>
      if !self.headless && @JniRuntime.is_android() {
        match resolve_android_context(self.context, self.activity) {
          Some(ctx) => {
            let sp = ctx.get_shared_preferences(self.widget_prefs_name, 0)
            sp.get_string(key, None)
          }
          None => None
        }
      } else {
        None
      }
  }
}

///|
/// Returns the stored timeline entries for `(kind, family)`.
pub fn AndroidExtensionsDriver::widget_timeline(
  self : AndroidExtensionsDriver,
  kind : String,
  family : @caps_extensions.WidgetFamily,
) -> Array[@caps_extensions.WidgetTimelineEntry] {
  self.mem.widget_timeline(kind, family)
}

///|
/// Returns the number of widget reload notifications dispatched.
pub fn AndroidExtensionsDriver::widget_reload_count(
  self : AndroidExtensionsDriver,
) -> Int32 {
  self.mem.widget_reload_count()
}

///|
/// Returns the currently registered dynamic shortcuts.
pub fn AndroidExtensionsDriver::shortcuts(
  self : AndroidExtensionsDriver,
) -> Array[@caps_extensions.AppShortcutItem] {
  self.mem.shortcuts()
}

///|
/// Dispatches a shortcut selection by `id` to registered `on_shortcut` listeners.
pub fn AndroidExtensionsDriver::simulate_shortcut(
  self : AndroidExtensionsDriver,
  id : String,
) -> Bool {
  self.mem.simulate_shortcut(id)
}

///|
/// Registers an in-memory / mock Play Asset Delivery pack for tests and headless runs.
pub fn AndroidExtensionsDriver::register_asset_pack(
  self : AndroidExtensionsDriver,
  pack_id : String,
  install_path : String,
  files : Map[String, Bytes],
  initially_installed~ : Bool = false,
) -> Unit {
  self.mem.register_asset_pack(
    pack_id,
    install_path,
    files,
    initially_installed~,
  )
}

///|
/// Overrides the tracked `AssetPackState` for `pack_id`.
pub fn AndroidExtensionsDriver::set_asset_pack_state(
  self : AndroidExtensionsDriver,
  pack_id : String,
  state : @caps_extensions.AssetPackState,
) -> Unit {
  self.mem.set_asset_pack_state(pack_id, state)
}

///|
fn AndroidExtensionsDriver::resolve_asset_pack_dir(
  self : AndroidExtensionsDriver,
  pack_id : String,
) -> String? {
  match self.asset_packs_root {
    Some(root) if root.trim().to_owned() != "" => Some("\{root}/\{pack_id}")
    _ =>
      if @JniRuntime.is_android() {
        match resolve_android_context(self.context, self.activity) {
          Some(ctx) => Some("\{ctx.files_dir().path()}/assetpacks/\{pack_id}")
          None => None
        }
      } else {
        None
      }
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn update_widget_timeline(
  self,
  kind,
  family,
  entries,
) {
  if kind.trim().to_owned() == "" {
    return Err("widget kind must not be empty")
  }
  if self.headless {
    let payload_json = encode_widget_timeline_json(kind, family, entries)
    self.widget_payloads.set(widget_store_key(kind, family), payload_json)
    return @caps_extensions.ExtensionsDriver::update_widget_timeline(
      self.mem,
      kind,
      family,
      entries,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android AppWidget updates require Android JNI runtime")
  }
  let payload_json = encode_widget_timeline_json(kind, family, entries)
  let key = widget_store_key(kind, family)
  self.widget_payloads.set(key, payload_json)
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) => {
      let sp = ctx.get_shared_preferences(self.widget_prefs_name, 0)
      let editor = sp.edit()
      ignore(editor.put_string(key, Some(payload_json)))
      editor.apply()
      Ok(())
    }
    None => Err("Android Context unavailable for widget timeline")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn reload_widgets(
  self,
  kind,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::reload_widgets(self.mem, kind)
  }
  if !@JniRuntime.is_android() {
    return Err("Android AppWidget reload requires Android JNI runtime")
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) => {
      let intent = @AndroidContent.Intent::new_string(
        "android.appwidget.action.APPWIDGET_UPDATE",
      )
      ignore(intent.set_package(Some(ctx.package_name())))
      match kind {
        Some(k) => ignore(intent.put_extra("app.widget.kind", Some(k)))
        None => ()
      }
      ctx.send_broadcast(intent)
      Ok(())
    }
    None => Err("Android Context unavailable for widget reload")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn start_live_activity(
  self,
  kind,
  attributes_json,
  content_json,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::start_live_activity(
      self.mem,
      kind,
      attributes_json,
      content_json,
    )
  }
  Err("live activities require Android Live Updates bridge")
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn update_live_activity(
  self,
  activity_id,
  content_json,
  alert_title,
  alert_body,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::update_live_activity(
      self.mem,
      activity_id,
      content_json,
      alert_title,
      alert_body,
    )
  }
  Err("live activities require Android Live Updates bridge")
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn end_live_activity(
  self,
  activity_id,
  final_content_json,
  dismissal_policy,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::end_live_activity(
      self.mem,
      activity_id,
      final_content_json,
      dismissal_policy,
    )
  }
  Err("live activities require Android Live Updates bridge")
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn on_live_activity_token(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_live_activity_token(self.mem, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn set_shortcuts(
  self,
  items,
) {
  for item in items {
    if item.id.trim().to_owned() == "" || item.title.trim().to_owned() == "" {
      return Err("shortcut id and title must not be empty")
    }
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_shortcuts(self.mem, items)
  }
  if !@JniRuntime.is_android() {
    return Err("Android ShortcutManager requires Android JNI runtime")
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) =>
      match ctx.get_system_service(@AndroidContent.Context_SHORTCUT_SERVICE) {
        Some(svc) => {
          let sm = @AndroidContentPm.ShortcutManager::from_jobject(
            svc.as_jobject(),
          )
          let pm = @AndroidContentPm.PackageManager::from_jobject(
            ctx.package_manager(),
          )
          let pkg = ctx.package_name()
          let jlist : @JavaUtil.ArrayList[@AndroidContentPm.ShortcutInfo] = @JavaUtil.ArrayList::new()
          for item in items {
            let intent = match pm.get_launch_intent_for_package(pkg) {
              Some(launch) => launch
              None => {
                let fallback = @AndroidContent.Intent::new_string(
                  "android.intent.action.VIEW",
                )
                ignore(fallback.set_package(Some(pkg)))
                fallback
              }
            }
            ignore(intent.put_extra("app.shortcut.id", Some(item.id)))
            ignore(
              intent.put_extra(
                "app.shortcut.user_info_json",
                Some(item.user_info_json),
              ),
            )
            let builder = @AndroidContentPm.ShortcutInfo_Builder::new(
              ctx,
              item.id,
            )
            ignore(builder.set_short_label(item.title))
            match item.subtitle {
              Some(sub) if sub.trim().to_owned() != "" =>
                ignore(builder.set_long_label(sub))
              _ => ()
            }
            ignore(builder.set_intent(intent))
            ignore(jlist.add(builder.build()))
          }
          ignore(sm.set_dynamic_shortcuts(jlist))
          Ok(())
        }
        None => Err("Android ShortcutManager unavailable")
      }
    None => Err("Android Context unavailable for shortcuts")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn on_shortcut(
  self,
  cb,
) {
  if self.headless {
    @caps_extensions.ExtensionsDriver::on_shortcut(self.mem, cb)
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn asset_pack_state(
  self,
  pack_id,
) {
  if !android_is_safe_pack_id(pack_id) {
    return @caps_extensions.AssetPackState::Failed("invalid asset pack id")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::asset_pack_state(
      self.mem,
      pack_id,
    )
  }
  if @JniRuntime.is_android() {
    match self.resolve_asset_pack_dir(pack_id) {
      Some(dir) =>
        match android_fs_stat(dir) {
          Some((true, _, _)) => @caps_extensions.AssetPackState::Installed(dir)
          _ => @caps_extensions.AssetPackState::NotInstalled
        }
      None => @caps_extensions.AssetPackState::NotInstalled
    }
  } else {
    @caps_extensions.AssetPackState::NotInstalled
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn request_asset_pack(
  self,
  pack_id,
) {
  if !android_is_safe_pack_id(pack_id) {
    return Err("invalid asset pack id")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::request_asset_pack(
      self.mem,
      pack_id,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Play Asset Delivery requires Android JNI runtime")
  }
  match @caps_extensions.ExtensionsDriver::asset_pack_state(self, pack_id) {
    Installed(dir) => Ok(@caps_extensions.AssetPackState::Installed(dir))
    _ =>
      Err(
        "Play Asset Delivery pack '\{pack_id}' is not installed and AssetPackManager SDK is not attached",
      )
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn read_asset_pack_file(
  self,
  pack_id,
  rel_path,
) {
  if !android_is_safe_pack_id(pack_id) {
    return Err("invalid asset pack id: '\{pack_id}'")
  }
  if !android_is_safe_asset_rel_path(rel_path) {
    return Err("unsafe asset pack relative path: '\{rel_path}'")
  }
  if self.headless {
    return @caps_extensions.ExtensionsDriver::read_asset_pack_file(
      self.mem,
      pack_id,
      rel_path,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Play Asset Delivery requires Android JNI runtime")
  }
  match @caps_extensions.ExtensionsDriver::asset_pack_state(self, pack_id) {
    Installed(dir) => android_fs_read_all("\{dir}/\{rel_path}")
    _ => Err("asset pack '\{pack_id}' is not installed")
  }
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn is_watch_complications_supported(
  self,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::is_watch_complications_supported(
      self.mem,
    )
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  is_wear_os(context=ctx_opt)
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn is_wear_tiles_supported(
  self,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::is_wear_tiles_supported(self.mem)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  is_wear_os(context=ctx_opt)
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn is_watch_extensions_supported(
  self,
) {
  @caps_extensions.ExtensionsDriver::is_watch_complications_supported(self) ||
  @caps_extensions.ExtensionsDriver::is_wear_tiles_supported(self)
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn set_watch_complications(
  self,
  entries,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_watch_complications(
      self.mem,
      entries,
    )
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if !is_wear_os(context=ctx_opt) {
    return Err("Wear OS complications are only supported on Wear OS devices")
  }
  let arr : Array[Json] = []
  for entry in entries {
    if entry.id.trim().to_owned() == "" {
      return Err("watch complication entry id must not be empty")
    }
    arr.push(entry.to_json())
  }
  let payload_json = Json::object({ "entries": Json::array(arr) }).stringify()
  self.watch_complications = entries.copy()
  self.widget_payloads.set("wear_complications", payload_json)
  if @JniRuntime.is_android() {
    match ctx_opt {
      Some(ctx) => {
        let sp = ctx.get_shared_preferences(self.widget_prefs_name, 0)
        let editor = sp.edit()
        ignore(editor.put_string("wear_complications", Some(payload_json)))
        editor.apply()
        let cls_name = self.complication_service_class.unwrap_or(
          "\{ctx.package_name()}.CapsComplicationDataSourceService",
        )
        ignore(request_wear_complication_update(ctx, cls_name))
      }
      None => ()
    }
  }
  Ok(())
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn clear_watch_complications(
  self,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::clear_watch_complications(
      self.mem,
    )
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if !is_wear_os(context=ctx_opt) {
    return Err("Wear OS complications are only supported on Wear OS devices")
  }
  let payload_json = Json::object({ "entries": Json::array([]) }).stringify()
  self.watch_complications = []
  self.widget_payloads.set("wear_complications", payload_json)
  if @JniRuntime.is_android() {
    match ctx_opt {
      Some(ctx) => {
        let sp = ctx.get_shared_preferences(self.widget_prefs_name, 0)
        let editor = sp.edit()
        ignore(editor.put_string("wear_complications", Some(payload_json)))
        editor.apply()
        let cls_name = self.complication_service_class.unwrap_or(
          "\{ctx.package_name()}.CapsComplicationDataSourceService",
        )
        ignore(request_wear_complication_update(ctx, cls_name))
      }
      None => ()
    }
  }
  Ok(())
}

///|
pub impl @caps_extensions.ExtensionsDriver for AndroidExtensionsDriver with fn set_wear_tile(
  self,
  spec,
) {
  if self.headless {
    return @caps_extensions.ExtensionsDriver::set_wear_tile(self.mem, spec)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if !is_wear_os(context=ctx_opt) {
    return Err("Wear OS Tiles are only supported on Wear OS devices")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("wear tile id must not be empty")
  }
  let payload_json = spec.to_json().stringify()
  let key = "wear_tile::\{spec.id}"
  self.wear_tiles.set(spec.id, spec)
  self.widget_payloads.set(key, payload_json)
  if @JniRuntime.is_android() {
    match ctx_opt {
      Some(ctx) => {
        let sp = ctx.get_shared_preferences(self.widget_prefs_name, 0)
        let editor = sp.edit()
        ignore(editor.put_string(key, Some(payload_json)))
        editor.apply()
        let cls_name = self.tile_service_class.unwrap_or(
          "\{ctx.package_name()}.CapsWearTileService",
        )
        ignore(request_wear_tile_update(ctx, cls_name))
      }
      None => ()
    }
  }
  Ok(())
}

// ============================================================================
// 5. AndroidRecorderDriver (Crash-Safe WAV Writer/Repairer + Video Export State)
// ============================================================================

///|
fn android_fs_append_all(path : String, data : Bytes) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  try {
    let fos = @JavaIo.FileOutputStream::new_string_bool(path, true)
    defer (fos.close() catch { _ => () })
    let arr = @JniRuntime.JByteArray::of_bytes(data[:])
    fos.write(arr)
    Ok(())
  } catch {
    e => Err("\{e}")
  }
}

///|
/// Repairs a crash-interrupted WAV byte buffer using `@caps_recorder.repair_wav_header`.
pub fn android_repair_wav_bytes(raw : Bytes) -> Bytes {
  @caps_recorder.repair_wav_header(raw)
}

///|
/// Android crash-safe WAV audio recorder and offscreen UI-to-Video export driver.
///
/// - Writes an initial 44-byte placeholder RIFF/WAVE header via
///   `@caps_recorder.build_wav_header(spec, 0)` on `start_audio_recording`
///   (and persists it to `output_path` on Android via `JavaIo`).
/// - Appends streaming PCM frames via `append_audio_pcm`.
/// - Patches RIFF and `data` chunk sizes via `@caps_recorder.repair_wav_header`
///   on `stop_audio_recording` or crash recovery (`repair_wav_file`).
/// - Tracks validated offscreen RGBA + PCM video export sessions.
