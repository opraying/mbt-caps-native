///|
/// Unified Android `NativeCapBundle` factory wiring JNI / AAudio / SecureRandom /
/// NotificationChannel / AndroidWebView / MediaPlayer / AndroidSqlite drivers.

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn kv_get(
  self,
  k,
) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn kv_clear(
  self,
) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn kv_keys(
  self,
) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn net_poll(
  self,
) {
  self.net_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn net_cancel(
  _self,
  _h,
) {
  ()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_poll(
  self,
) {
  self.io_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_consume(
  self,
  r,
) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn io_bytes(
  self,
  x,
) {
  self.io_bytes(x)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_open(
  self,
  m,
) {
  self.file_panel_open(m)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_save(
  self,
  m,
) {
  self.file_panel_save(m)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_info(
  self,
) {
  self.file_panel_info()
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_read_bytes(
  self,
  i,
  o,
  l,
) {
  self.file_panel_read_bytes(i, o, l)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_write(
  self,
  i,
  o,
  s,
) {
  self.file_panel_write(i, o, s)
}

///|
pub impl @caps_bundle.CoreCapTransport for AndroidCapBridge with fn file_panel_poll_done(
  self,
) {
  self.file_panel_poll_done()
}

///|
/// Honest non-headless PTY driver for Android sandboxed apps (where arbitrary
/// PTY subprocess spawning is unavailable). `MemoryPtyDriver` is only mounted
/// when `headless == true`.
priv struct AndroidUnsupportedPtyDriver {
  backend : String
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn backend_name(
  self,
) {
  self.backend
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY subprocess spawning is unavailable in the Android app sandbox")
}

///|
pub fn android_cap_bundle(
  caps : AndroidCapBridge,
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
  live_window_insets~ : (() -> (Double, Double, Double, Double))? = None,
  viewport_metrics~ : AndroidViewportMetrics? = None,
  set_rotary_motion_listener~ : (((@AndroidView.MotionEvent) -> Unit) -> Unit)? = None,
  set_rotary_crown_listener~ : (((@caps_device.RotaryCrownEvent) -> Unit) -> Unit)? = None,
  wake_fn~ : () -> Unit = fn() { () },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  set_android_window_activity(activity)
  let resolved_context = resolve_android_context(context, activity)
  let clipboard : &@caps_clipboard.ClipboardDriver = AndroidClipboardDriver::new(
    caps,
  )
  let core = @caps_bundle.CoreCapHooks::from_transport(
    caps,
    clipboard~,
    sys_info=fn() {
      {
        platform: "android",
        arch: "arm64",
        hostname: "android",
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: 1,
      }
    },
    wake_fn~,
    enable_file_panel=!headless &&
      (activity is Some(_) || caps.has_simulated_file_panel()),
  )
  let pty : &@caps_terminal.PtyDriver = if headless {
    (@caps_terminal.MemoryPtyDriver::new() : &@caps_terminal.PtyDriver)
  } else {
    let unsupported : AndroidUnsupportedPtyDriver = {
      backend: "unsupported-android",
    }
    (unsupported : &@caps_terminal.PtyDriver)
  }
  let device = AndroidDeviceDriver::new(
    headless~,
    context=resolved_context,
    activity~,
    live_window_insets~,
  )
  match set_rotary_motion_listener {
    Some(register) =>
      register(fn(ev) { ignore(device.dispatch_rotary_motion_event(ev)) })
    None => ()
  }
  match set_rotary_crown_listener {
    Some(register) => register(fn(ev) { device.dispatch_rotary_crown(ev) })
    None => ()
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=AndroidWindowManager::new(viewport_metrics~),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=AndroidAudioOutputDriver::new(),
    audio_codec=Some(android_audio_codec()),
    audio_input=Some(android_audio_input_driver()),
    crypto=AndroidCryptoDriver::new(headless~),
    dialog=AndroidDialogDriver::new(headless~, activity~),
    notification=AndroidNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AndroidSqliteDriver::new(),
    pty~,
    clipboard~,
    app_links~,
    single_instance=AndroidSingleInstanceDriver::new(headless~),
    login_item=AndroidUnsupportedLoginItemDriver::new(headless~),
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=AndroidCameraDriver::new(headless~, context=resolved_context),
    biometrics=AndroidBiometricsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    haptics=AndroidHapticsDriver::new(headless~, context=resolved_context),
    share=AndroidShareDriver::new(headless~, context=resolved_context),
    netproxy=AndroidProxyResolverDriver::new(headless~),
    discovery=AndroidDiscoveryDriver::new(headless~, context=resolved_context),
    permissions=AndroidPermissionDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    sensors=AndroidSensorDriver::new(headless~),
    eyedropper=android_eyedropper_provider(),
    updater=android_updater_driver(),
    iap=AndroidBillingDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    push=AndroidPushDriver::new(headless~, context=resolved_context),
    location=AndroidLocationDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    auth=AndroidAuthDriver::new(headless~, context=resolved_context, activity~),
    bluetooth=AndroidBleDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    nfc=AndroidNfcDriver::new(headless~, context=resolved_context, activity~),
    power=AndroidPowerDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    background=AndroidBackgroundDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    speech=AndroidSpeechDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    now_playing=AndroidNowPlayingDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    vision=AndroidVisionDriver::new(headless~, context=resolved_context),
    gamepad=AndroidGamepadDriver::new(headless~),
    cloud_sync=AndroidCloudSyncDriver::new(headless~, context=resolved_context),
    diagnostics=AndroidDiagnosticsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    compliance=AndroidComplianceDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    extensions=AndroidExtensionsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    recorder=AndroidRecorderDriver::new(headless~, context=resolved_context),
    pim=AndroidPimDriver::new(headless~, context=resolved_context, activity~),
    health=AndroidHealthDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    device~,
    print_pdf=AndroidPrintPdfDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    gameservices=AndroidGameServicesDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    webrtc=AndroidWebRtcDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    maps=AndroidMapsDriver::new(headless~, context=resolved_context, activity~),
    photos=AndroidPhotosDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    imageedit=AndroidImageEditDriver::new(headless~),
    analytics=AndroidAnalyticsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    // Honest: Google Wearable Data Layer requires Play Services
    // (`play-services-wearable`), which is not bundled; do not fake with
    // `MemoryCompanionDriver`.
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    transport=Some(caps),
  )
}
