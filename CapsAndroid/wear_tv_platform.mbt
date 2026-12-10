///|
/// Pure-MoonBit Android Wear OS & Android TV native JNI platform detection,
/// round-screen & overscan layout math, rotary crown / D-Pad input mapping,
/// `Notification.WearableExtender` / `Notification.TvExtender` bridges, and
/// AndroidX Wear OS Complications (`ComplicationData` /
/// `ComplicationDataSourceUpdateRequester`) & Tiles (`ProtoLayout` /
/// `TileService.getUpdater`) bridges over `opraying/jni`.

// ============================================================================
// 1. Platform detection (`PackageManager.hasSystemFeature` + `Configuration`)
// ============================================================================

///|
/// Snapshot of Android form-factor / display flags used for host unit testing
/// overrides. In production (`None`), all probes query real Android JNI
/// (`PackageManager.hasSystemFeature`, `Configuration.isScreenRound`,
/// `Configuration.uiMode`, `DisplayMetrics`).
#derive(Eq, Debug)
pub(all) struct AndroidPlatformProfile {
  is_wear_os : Bool
  is_android_tv : Bool
  is_round_watch_screen : Bool
  is_tablet : Bool
  screen_width_px : Double
  screen_height_px : Double
}

///|
pub fn AndroidPlatformProfile::phone(
  screen_width_px~ : Double = 1080.0,
  screen_height_px~ : Double = 2400.0,
) -> AndroidPlatformProfile {
  {
    is_wear_os: false,
    is_android_tv: false,
    is_round_watch_screen: false,
    is_tablet: false,
    screen_width_px,
    screen_height_px,
  }
}

///|
pub fn AndroidPlatformProfile::wear_os(
  round~ : Bool = true,
  screen_width_px~ : Double = 450.0,
  screen_height_px~ : Double = 450.0,
) -> AndroidPlatformProfile {
  {
    is_wear_os: true,
    is_android_tv: false,
    is_round_watch_screen: round,
    is_tablet: false,
    screen_width_px,
    screen_height_px,
  }
}

///|
pub fn AndroidPlatformProfile::android_tv(
  screen_width_px~ : Double = 1920.0,
  screen_height_px~ : Double = 1080.0,
) -> AndroidPlatformProfile {
  {
    is_wear_os: false,
    is_android_tv: true,
    is_round_watch_screen: false,
    is_tablet: false,
    screen_width_px,
    screen_height_px,
  }
}

///|
pub fn AndroidPlatformProfile::tablet(
  screen_width_px~ : Double = 2560.0,
  screen_height_px~ : Double = 1600.0,
) -> AndroidPlatformProfile {
  {
    is_wear_os: false,
    is_android_tv: false,
    is_round_watch_screen: false,
    is_tablet: true,
    screen_width_px,
    screen_height_px,
  }
}

///|
let android_platform_profile_override : Ref[AndroidPlatformProfile?] = {
  val: None,
}

///|
/// Installs or clears a test override for Android Wear OS / TV platform probes.
/// Always pass `None` to restore real JNI probing.
pub fn set_android_platform_profile_override(
  profile : AndroidPlatformProfile?,
) -> Unit {
  android_platform_profile_override.val = profile
}

///|
/// Runs `f` with `profile` temporarily installed as the Android platform probe
/// override, restoring the previous value via `defer`.
pub fn[T] with_android_platform_profile_override(
  profile : AndroidPlatformProfile?,
  f : () -> T raise?,
) -> T raise? {
  let prev = android_platform_profile_override.val
  android_platform_profile_override.val = profile
  defer {
    android_platform_profile_override.val = prev
  }
  f()
}

///|
fn wear_tv_resolve_ctx(
  context : @AndroidContent.Context?,
) -> @AndroidContent.Context? {
  match context {
    Some(c) => Some(c)
    None => get_android_context()
  }
}

///|
fn wear_tv_has_system_feature(
  ctx : @AndroidContent.Context,
  feature : String,
) -> Bool {
  let pm = @AndroidContentPm.PackageManager::from_jobject(ctx.package_manager())
  let has = pm.has_system_feature(feature)
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  has
}

///|
fn wear_tv_ui_mode_type(ctx : @AndroidContent.Context) -> Int32? {
  match ctx.resources().configuration() {
    Some(cfg) => {
      let mode = cfg.get_ui_mode()
      @JniRuntime.check_jni() catch {
        _ => return None
      }
      Some(mode & @AndroidContentRes.Configuration_UI_MODE_TYPE_MASK)
    }
    None => None
  }
}

///|
/// Returns `true` when running on a Wear OS watch (`PackageManager.FEATURE_WATCH`
/// = `android.hardware.type.watch` or `Configuration.UI_MODE_TYPE_WATCH`).
pub fn is_wear_os(context~ : @AndroidContent.Context? = None) -> Bool {
  match android_platform_profile_override.val {
    Some(p) => return p.is_wear_os
    None => ()
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match wear_tv_resolve_ctx(context) {
    None => false
    Some(ctx) =>
      wear_tv_has_system_feature(
        ctx,
        @AndroidContentPm.PackageManager_FEATURE_WATCH,
      ) ||
      wear_tv_ui_mode_type(ctx) ==
      Some(@AndroidContentRes.Configuration_UI_MODE_TYPE_WATCH)
  }
}

///|
/// Returns `true` when running on Android TV (`PackageManager.FEATURE_LEANBACK`
/// = `android.software.leanback`, `FEATURE_LEANBACK_ONLY`, or
/// `Configuration.UI_MODE_TYPE_TELEVISION`).
pub fn is_android_tv(context~ : @AndroidContent.Context? = None) -> Bool {
  match android_platform_profile_override.val {
    Some(p) => return p.is_android_tv
    None => ()
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match wear_tv_resolve_ctx(context) {
    None => false
    Some(ctx) =>
      wear_tv_has_system_feature(
        ctx,
        @AndroidContentPm.PackageManager_FEATURE_LEANBACK,
      ) ||
      wear_tv_has_system_feature(
        ctx,
        @AndroidContentPm.PackageManager_FEATURE_LEANBACK_ONLY,
      ) ||
      wear_tv_ui_mode_type(ctx) ==
      Some(@AndroidContentRes.Configuration_UI_MODE_TYPE_TELEVISION)
  }
}

///|
/// Returns `true` when running on a circular Wear OS screen
/// (`Configuration.isScreenRound()`).
pub fn is_round_watch_screen(
  context~ : @AndroidContent.Context? = None,
) -> Bool {
  match android_platform_profile_override.val {
    Some(p) => return p.is_round_watch_screen
    None => ()
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match wear_tv_resolve_ctx(context) {
    None => false
    Some(ctx) =>
      match ctx.resources().configuration() {
        Some(cfg) => {
          let round = cfg.is_screen_round()
          @JniRuntime.check_jni() catch {
            _ => return false
          }
          round
        }
        None => false
      }
  }
}

///|
/// Returns `true` when the Android display qualifies as a tablet
/// (`Configuration.smallestScreenWidthDp >= 600` and not Wear OS / Android TV).
pub fn is_android_tablet(context~ : @AndroidContent.Context? = None) -> Bool {
  match android_platform_profile_override.val {
    Some(p) => return p.is_tablet && !p.is_wear_os && !p.is_android_tv
    None => ()
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match wear_tv_resolve_ctx(context) {
    None => false
    Some(ctx) =>
      match ctx.resources().configuration() {
        Some(cfg) => {
          let sw = cfg.get_smallest_screen_width_dp()
          @JniRuntime.check_jni() catch {
            _ => return false
          }
          sw >= 600
        }
        None => false
      }
  }
}

///|
/// Returns the active display dimensions `(width_px, height_px)` from
/// `Resources.getDisplayMetrics()`.
pub fn android_screen_dimensions_px(
  context~ : @AndroidContent.Context? = None,
) -> (Double, Double) {
  match android_platform_profile_override.val {
    Some(p) => return (p.screen_width_px, p.screen_height_px)
    None => ()
  }
  if !@JniRuntime.is_android() {
    return (0.0, 0.0)
  }
  match wear_tv_resolve_ctx(context) {
    None => (0.0, 0.0)
    Some(ctx) =>
      match ctx.resources().display_metrics() {
        Some(dm) => {
          let w = dm.get_width_pixels().to_double()
          let h = dm.get_height_pixels().to_double()
          @JniRuntime.check_jni() catch {
            _ => return (0.0, 0.0)
          }
          (w, h)
        }
        None => (0.0, 0.0)
      }
  }
}

// ============================================================================
// 2. Wear OS round-screen safe insets, platter margin & TV overscan insets
// ============================================================================

///|
/// Computes Wear OS inscribed-square safe area insets (`14.64466%` per side,
/// `(1.0 - sqrt(0.5)) / 2.0`) for circular watch displays.
pub fn compute_round_watch_safe_insets(
  width : Double,
  height : Double,
) -> @caps_device.SafeAreaInsets {
  @caps_device.compute_round_watch_safe_insets(width, height)
}

///|
/// Computes the Wear OS Material 3 horizontal platter margin (`5.2%` of screen
/// width). Clamps non-positive or NaN widths safely to `0.0`.
pub fn wear_platter_margin_px(width : Double) -> Double {
  if width.is_nan() || width <= 0.0 {
    0.0
  } else {
    width * 0.052
  }
}

///|
/// Computes standard Android TV overscan safe insets (`5%` horizontal and
/// vertical margins; falls back to `48.0px` horizontal / `27.0px` vertical
/// when screen dimensions are unavailable).
pub fn compute_tv_overscan_insets(
  width : Double,
  height : Double,
) -> @caps_device.SafeAreaInsets {
  let valid = !width.is_nan() && !height.is_nan() && width > 0.0 && height > 0.0
  let horiz = if valid { width * 0.05 } else { 48.0 }
  let vert = if valid { height * 0.05 } else { 27.0 }
  @caps_device.SafeAreaInsets::new(
    top=vert,
    right=horiz,
    bottom=vert,
    left=horiz,
    is_round_display=false,
  )
}

// ============================================================================
// 3. Wear OS rotary crown input normalization (`SOURCE_ROTARY_ENCODER`)
// ============================================================================

///|
/// `android.view.InputDevice.SOURCE_ROTARY_ENCODER` (`0x00400000` = `4194304`).
pub const ANDROID_SOURCE_ROTARY_ENCODER : Int32 = @AndroidView.InputDevice_SOURCE_ROTARY_ENCODER

///|
/// `android.view.MotionEvent.AXIS_SCROLL` (`26`).
pub const ANDROID_AXIS_SCROLL : Int32 = @AndroidView.MotionEvent_AXIS_SCROLL

///|
/// Normalizes a raw Android rotary encoder sample (`SOURCE_ROTARY_ENCODER` +
/// `AXIS_SCROLL`) into a portable `@caps_device.RotaryCrownEvent`.
///
/// Follows the Android Wear OS sign convention where `-raw_axis_scroll * scroll_factor`
/// maps clockwise rotation to positive scroll delta (pixels), with velocity in
/// pixels per second derived from `dt_ms`. Returns `None` when `source` does
/// not include `SOURCE_ROTARY_ENCODER`, `axis != AXIS_SCROLL`, or the raw value
/// is NaN.
pub fn normalize_rotary_crown_event(
  source : Int32,
  axis : Int32,
  raw_axis_scroll : Double,
  scroll_factor~ : Double = 64.0,
  dt_ms~ : Int64 = 16L,
  timestamp_ms~ : Int64 = 0L,
) -> @caps_device.RotaryCrownEvent? {
  if (source & ANDROID_SOURCE_ROTARY_ENCODER) == 0 {
    return None
  }
  if axis != ANDROID_AXIS_SCROLL {
    return None
  }
  if raw_axis_scroll.is_nan() || scroll_factor.is_nan() {
    return None
  }
  let delta = -raw_axis_scroll * scroll_factor
  let velocity = if dt_ms > 0L {
    delta * 1000.0 / dt_ms.to_double()
  } else {
    0.0
  }
  Some(@caps_device.RotaryCrownEvent::new(delta, velocity~, timestamp_ms~))
}

///|
/// Extracts and normalizes a Wear OS rotary crown event from a live Android
/// `MotionEvent` using `MotionEvent::rotary_scroll()` and
/// `ViewConfiguration.getScaledVerticalScrollFactor()`.
pub fn rotary_crown_event_from_motion_event(
  event : @AndroidView.MotionEvent,
  context~ : @AndroidContent.Context? = None,
  dt_ms~ : Int64 = 16L,
) -> @caps_device.RotaryCrownEvent? {
  if !@JniRuntime.is_android() {
    return None
  }
  let raw_scroll = match event.rotary_scroll() {
    Some(v) => v.to_double()
    None => return None
  }
  let factor = match wear_tv_resolve_ctx(context) {
    Some(ctx) => @AndroidView.scaled_vertical_scroll_factor(ctx).to_double()
    None => 64.0
  }
  let ts = event.event_time()
  normalize_rotary_crown_event(
    ANDROID_SOURCE_ROTARY_ENCODER,
    ANDROID_AXIS_SCROLL,
    raw_scroll,
    scroll_factor=factor,
    dt_ms~,
    timestamp_ms=ts,
  )
}

// ============================================================================
// 4. Android TV D-Pad / remote keycode mapping (`android.view.KeyEvent`)
// ============================================================================

///|
/// Semantic Android TV remote / Leanback D-Pad actions mapped from
/// `android.view.KeyEvent.KEYCODE_*`.
#derive(Eq, Debug)
pub(all) enum AndroidTvRemoteAction {
  DpadUp
  DpadDown
  DpadLeft
  DpadRight
  Select
  Back
  PlayPause
  Menu
}

///|
/// Maps an Android `KeyEvent.KEYCODE_*` integer into an `AndroidTvRemoteAction`.
pub fn map_android_tv_keycode(keycode : Int32) -> AndroidTvRemoteAction? {
  if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_UP {
    Some(AndroidTvRemoteAction::DpadUp)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_DOWN {
    Some(AndroidTvRemoteAction::DpadDown)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_LEFT {
    Some(AndroidTvRemoteAction::DpadLeft)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_RIGHT {
    Some(AndroidTvRemoteAction::DpadRight)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_DPAD_CENTER ||
    keycode == @AndroidView.KeyEvent_KEYCODE_ENTER ||
    keycode == @AndroidView.KeyEvent_KEYCODE_NUMPAD_ENTER {
    Some(AndroidTvRemoteAction::Select)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_BACK {
    Some(AndroidTvRemoteAction::Back)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_MEDIA_PLAY_PAUSE {
    Some(AndroidTvRemoteAction::PlayPause)
  } else if keycode == @AndroidView.KeyEvent_KEYCODE_MENU {
    Some(AndroidTvRemoteAction::Menu)
  } else {
    None
  }
}

///|
/// Maps a live Android `KeyEvent` to an `AndroidTvRemoteAction`.
pub fn map_android_tv_key_event(
  event : @AndroidView.KeyEvent,
) -> AndroidTvRemoteAction? {
  if !@JniRuntime.is_android() {
    return None
  }
  map_android_tv_keycode(event.key_code())
}

// ============================================================================
// 5. Wear OS & Android TV Notification Extender JNI bridges
// ============================================================================

///|
/// Extends an `android.app.Notification.Builder` with
/// `Notification.WearableExtender` options over JNI.
pub fn apply_wearable_notification_extender(
  builder : @AndroidApp.Notification_Builder,
  bridge_tag~ : String? = None,
  dismissal_id~ : String? = None,
  available_offline~ : Bool = true,
) -> Result[@AndroidApp.Notification_Builder, String] {
  if !@JniRuntime.is_android() {
    return Err("Notification.WearableExtender requires Android runtime")
  }
  let ext = @AndroidApp.Notification_WearableExtender::new()
  match bridge_tag {
    Some(tag) if tag.trim().to_owned() != "" => ignore(ext.set_bridge_tag(tag))
    _ => ()
  }
  match dismissal_id {
    Some(did) if did.trim().to_owned() != "" =>
      ignore(ext.set_dismissal_id(did))
    _ => ()
  }
  ignore(ext.set_content_intent_available_offline(available_offline))
  let out = ext.extend_(builder)
  @JniRuntime.check_jni() catch {
    err => return Err("Notification.WearableExtender.extend failed: \{err}")
  }
  match out {
    Some(b) => Ok(b)
    None => Ok(builder)
  }
}

///|
/// Extends an `android.app.Notification.Builder` with
/// `Notification.TvExtender` (Android 15 / API 35+) over JNI.
pub fn apply_tv_notification_extender(
  builder : @AndroidApp.Notification_Builder,
  channel_id~ : String? = None,
  suppress_show_over_apps~ : Bool = false,
) -> Result[@AndroidApp.Notification_Builder, String] {
  if !@JniRuntime.is_android() {
    return Err("Notification.TvExtender requires Android runtime")
  }
  if !@AndroidApp.Notification_TvExtender::new_available() {
    return Err("Notification.TvExtender requires Android 15 (API 35+)")
  }
  try {
    let ext = @AndroidApp.Notification_TvExtender::new()
    match channel_id {
      Some(cid) if cid.trim().to_owned() != "" =>
        ignore(ext.set_channel_id(Some(cid)))
      _ => ()
    }
    ignore(ext.set_suppress_show_over_apps(suppress_show_over_apps))
    let extended = ext.extend_(builder)
    Ok(extended)
  } catch {
    err => Err("Notification.TvExtender failed: \{err}")
  }
}

// ============================================================================
// 6. Wear OS Complications & Tiles real JNI bridge helpers
// ============================================================================

///|
/// Builds a native AndroidX Wear OS `ComplicationData` object
/// (`ShortTextComplicationData`, `LongTextComplicationData`, or
/// `RangedValueComplicationData`) from a portable `WatchComplicationEntry`.
pub fn build_wear_complication_data(
  entry : @caps_extensions.WatchComplicationEntry,
) -> Result[@AndroidxWearWatchfaceComplicationsData.ComplicationData, String] {
  if !@JniRuntime.is_android() {
    return Err("Wear OS ComplicationData requires Android runtime")
  }
  let desc_text = @AndroidxWearWatchfaceComplicationsData.PlainComplicationText_Builder::new(
    "\{entry.title}: \{entry.value}",
  ).build()
  let title_text = @AndroidxWearWatchfaceComplicationsData.PlainComplicationText_Builder::new(
    entry.title,
  ).build()
  let body_str = match entry.short_text {
    Some(s) if s.trim().to_owned() != "" => s
    _ => entry.value
  }
  let value_text = @AndroidxWearWatchfaceComplicationsData.PlainComplicationText_Builder::new(
    body_str,
  ).build()
  let data = match entry.progress {
    Some(p) => {
      let clamped = if p < 0.0 { 0.0 } else if p > 1.0 { 1.0 } else { p }
      let b = @AndroidxWearWatchfaceComplicationsData.RangedValueComplicationData_Builder::new(
        Float::from_double(clamped),
        Float::from_double(0.0),
        Float::from_double(1.0),
        desc_text,
      )
      ignore(b.set_text(Some(value_text)))
      ignore(b.set_title(Some(title_text)))
      b.build().as_complication_data()
    }
    None =>
      match entry.family {
        @caps_extensions.WatchComplicationFamily::Rectangular
        | @caps_extensions.WatchComplicationFamily::ExtraLarge => {
          let long_text = @AndroidxWearWatchfaceComplicationsData.PlainComplicationText_Builder::new(
            entry.value,
          ).build()
          let b = @AndroidxWearWatchfaceComplicationsData.LongTextComplicationData_Builder::new(
            long_text, desc_text,
          )
          ignore(b.set_title(Some(title_text)))
          b.build().as_complication_data()
        }
        _ => {
          let b = @AndroidxWearWatchfaceComplicationsData.ShortTextComplicationData_Builder::new(
            value_text, desc_text,
          )
          ignore(b.set_title(Some(title_text)))
          b.build().as_complication_data()
        }
      }
  }
  @JniRuntime.check_jni() catch {
    err => return Err("Wear OS ComplicationData build failed: \{err}")
  }
  Ok(data)
}

///|
/// Requests a Wear OS watch-face complication refresh via
/// `ComplicationDataSourceUpdateRequester.create(ctx, component).requestUpdateAll()`.
pub fn request_wear_complication_update(
  ctx : @AndroidContent.Context,
  data_source_class_name : String,
) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("ComplicationDataSourceUpdateRequester requires Android runtime")
  }
  if data_source_class_name.trim().to_owned() == "" {
    return Err("complication data source class name must not be empty")
  }
  let cn = @AndroidContent.ComponentName::new_string_string(
    ctx.package_name(),
    data_source_class_name,
  )
  let requester = @AndroidxWearWatchfaceComplicationsDatasource.ComplicationDataSourceUpdateRequester::create(
    ctx, cn,
  )
  requester.request_update_all()
  @JniRuntime.check_jni() catch {
    err => return Err("ComplicationDataSourceUpdateRequester failed: \{err}")
  }
  Ok(())
}

///|
/// Builds a native AndroidX Wear OS `ProtoLayout` tree
/// (`LayoutElementBuilders.Layout` with `Column` + `Text` nodes) from a
/// portable `WearTileSpec`.
pub fn build_wear_tile_protolayout(
  spec : @caps_extensions.WearTileSpec,
) -> Result[@AndroidxWearProtolayout.LayoutElementBuilders_Layout, String] {
  if !@JniRuntime.is_android() {
    return Err("Wear OS ProtoLayout requires Android runtime")
  }
  let col = @AndroidxWearProtolayout.LayoutElementBuilders_Column_Builder::new()
  let title_el = @AndroidxWearProtolayout.LayoutElementBuilders_Text_Builder::new()
    .set_text_string(spec.title)
    .build()
  ignore(col.add_content(title_el))
  match spec.subtitle {
    Some(sub) if sub.trim().to_owned() != "" => {
      let sub_el = @AndroidxWearProtolayout.LayoutElementBuilders_Text_Builder::new()
        .set_text_string(sub)
        .build()
      ignore(col.add_content(sub_el))
    }
    _ => ()
  }
  let body_el = @AndroidxWearProtolayout.LayoutElementBuilders_Text_Builder::new()
    .set_text_string(spec.body)
    .build()
  ignore(col.add_content(body_el))
  let layout = @AndroidxWearProtolayout.LayoutElementBuilders_Layout_Builder::new()
    .set_root(col.build())
    .build()
  @JniRuntime.check_jni() catch {
    err => return Err("Wear OS ProtoLayout build failed: \{err}")
  }
  Ok(layout)
}

///|
/// Triggers a Wear OS Tile reload via
/// `TileService.getUpdater(ctx).requestUpdate(Class.forName(tile_service_class_name))`.
pub fn request_wear_tile_update(
  ctx : @AndroidContent.Context,
  tile_service_class_name : String,
) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("TileService.getUpdater requires Android runtime")
  }
  if tile_service_class_name.trim().to_owned() == "" {
    return Err("tile service class name must not be empty")
  }
  let cls = @JavaLang.Class::for_name(tile_service_class_name) catch {
    err =>
      return Err(
        "TileService class lookup failed for '\{tile_service_class_name}': \{err}",
      )
  }
  let updater = @AndroidxWearTiles.TileService::get_updater(ctx)
  updater.request_update(cls)
  @JniRuntime.check_jni() catch {
    err => return Err("TileService.getUpdater().requestUpdate failed: \{err}")
  }
  Ok(())
}
