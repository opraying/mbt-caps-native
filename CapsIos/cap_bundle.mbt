///|
/// Unified iOS `NativeCapBundle` factory wiring UIKit / Security / AudioToolbox /
/// UserNotifications / WKWebView / AVFoundation / Sqlite3 drivers.

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn kv_get(self, k) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn net_cancel(
  self,
  h,
) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_consume(
  self,
  r,
) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn io_bytes(
  self,
  x,
) {
  self.io_bytes(x)
}

///|
let ios_fp_items : Ref[Array[String]] = { val: [], }

///|
let ios_fp_status : Ref[String] = { val: "idle", }

///|
fn ios_fp_escape(s : String) -> String {
  Json::string(s).stringify()
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_open(
  _self,
  mode_str,
) {
  match @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH") {
    Some(p) if p != "" => {
      ios_fp_items.val = [p]
      ios_fp_status.val = "ready"
      return "ready"
    }
    _ => ()
  }
  let multiple = mode_str.contains("multi")
  match ios_present_doc_picker_open(fn() { None }, multiple) {
    Some(paths) if !paths.is_empty() => {
      ios_fp_items.val = paths
      ios_fp_status.val = "ready"
      "ready"
    }
    _ => {
      ios_fp_items.val = []
      ios_fp_status.val = "cancelled"
      "cancelled"
    }
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_save(
  _self,
  default_name,
) {
  match @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH") {
    Some(p) if p != "" => {
      ios_fp_items.val = [p]
      ios_fp_status.val = "ready"
      return "ready"
    }
    _ => ()
  }
  match ios_present_doc_picker_save(fn() { None }, default_name) {
    Some(p) => {
      ios_fp_items.val = [p]
      ios_fp_status.val = "ready"
      "ready"
    }
    None => {
      ios_fp_items.val = []
      ios_fp_status.val = "cancelled"
      "cancelled"
    }
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_info(
  _self,
) {
  let parts : Array[String] = []
  for p in ios_fp_items.val {
    parts.push(ios_fp_escape(p))
  }
  let joined = parts.join(",")
  "{\"status\":\{ios_fp_escape(ios_fp_status.val)},\"items\":[\{joined}]}"
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_read_bytes(
  _self,
  idx,
  off,
  len,
) {
  if idx < 0 || idx >= ios_fp_items.val.length() || off < 0 || len <= 0 {
    return b""
  }
  let url = @Foundation.NSURL::file_url_with_path(ios_fp_items.val[idx])
  match @Foundation.NSData::data_with_contents_of_url(url) {
    Some(d) => {
      let bytes = d.to_bytes()
      if off >= bytes.length() {
        return b""
      }
      let end = (off + len).min(bytes.length())
      Bytes::makei(end - off, fn(i) { bytes[off + i] })
    }
    None => b""
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_write(
  _self,
  idx,
  off,
  data,
) {
  if idx < 0 || idx >= ios_fp_items.val.length() || off < 0 {
    return -1
  }
  let url = @Foundation.NSURL::file_url_with_path(ios_fp_items.val[idx])
  if @Foundation.NSData::from_bytes(data).write_to_url_atomically(url, true) {
    data.length()
  } else {
    -1
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for IosCapBridge with fn file_panel_poll_done(
  _self,
) {
  if ios_fp_status.val == "ready" && !ios_fp_items.val.is_empty() {
    let p = ios_fp_items.val[0]
    ios_fp_status.val = "idle"
    Some(p)
  } else {
    None
  }
}

///|
/// Honest non-headless PTY driver for iOS sandboxed apps (where subprocess
/// PTY spawning is disallowed by iOS). `MemoryPtyDriver` is only mounted when
/// `headless == true`.
priv struct IosUnsupportedPtyDriver {
  backend : String
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn backend_name(
  self,
) {
  self.backend
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY subprocess spawning is unavailable in the iOS app sandbox")
}

///|
priv struct IosUnsupportedProcessDriver {
  reason : String
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn run(
  self,
  _spec,
) {
  Err(self.reason)
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn spawn(
  self,
  _spec,
) {
  Err(self.reason)
}

///|
pub fn ios_cap_bundle(
  caps : IosCapBridge,
  headless~ : Bool = false,
  width~ : Double = 390.0,
  height~ : Double = 844.0,
  scale~ : Double = 1.0,
  viewport_metrics~ : IosViewportMetrics? = None,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let eff_metrics = match viewport_metrics {
    Some(m) => m
    None => IosViewportMetrics::new(width~, height~, scale~)
  }
  let clipboard : &@caps_clipboard.ClipboardDriver = IosClipboardDriver::new(
    caps,
  )
  let core = @caps_bundle.CoreCapHooks::from_transport(
    caps,
    clipboard~,
    sys_info=fn() {
      {
        platform: "ios",
        arch: "arm64",
        hostname: caps.sys_hostname(),
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: caps.sys_cpu_count(),
      }
    },
    dirty_ref~,
    wake_fn~,
    enable_file_panel=true,
  )
  let pty : &@caps_terminal.PtyDriver = if headless {
    (@caps_terminal.MemoryPtyDriver::new() : &@caps_terminal.PtyDriver)
  } else {
    let unsupported : IosUnsupportedPtyDriver = { backend: "unsupported-ios", }
    (unsupported : &@caps_terminal.PtyDriver)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=IosWindowManager::new(viewport_metrics=eff_metrics),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=IosAudioOutputDriver::new(headless~),
    audio_codec=Some(ios_audio_codec()),
    audio_input=Some(ios_audio_input_driver(headless~)),
    crypto=IosCryptoDriver::new(),
    dialog=IosDialogDriver::new(headless~),
    notification=IosNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AppleSqliteDriver::new(),
    pty~,
    clipboard~,
    app_links~,
    single_instance=IosSingleInstanceDriver::new(headless~),
    login_item=IosUnsupportedLoginItemDriver::new(headless~),
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=IosCameraDriver::new(headless~),
    biometrics=IosBiometricsDriver::new(headless~),
    haptics=IosHapticsDriver::new(headless~),
    share=IosShareDriver::new(headless~),
    process=if headless {
      (@caps_process.MemoryProcessDriver::new() : &@caps_process.ProcessDriver)
    } else {
      let unsup : IosUnsupportedProcessDriver = {
        reason: "subprocess spawning is unavailable in the iOS app sandbox",
      }
      (unsup : &@caps_process.ProcessDriver)
    },
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=@apple_common.AppleDiscoveryDriver::new(headless~),
    permissions=IosPermissionDriver::new(headless~),
    sensors=IosSensorDriver::new(headless~),
    eyedropper=ios_eyedropper_provider(),
    updater=ios_updater_driver(),
    iap=IosIapDriver::new(headless~),
    push=IosPushDriver::new(headless~),
    location=ios_location_driver(headless~),
    auth=IosAuthDriver::new(headless~),
    bluetooth=ios_ble_driver(headless~),
    nfc=IosNfcDriver::new(headless~),
    power=IosPowerDriver::new(headless~),
    background=IosBackgroundDriver::new(headless~),
    speech=ios_speech_driver(headless~),
    now_playing=ios_now_playing_driver(headless~),
    vision=ios_vision_driver(headless~),
    gamepad=ios_gamepad_driver(headless~),
    cloud_sync=ios_cloud_sync_driver(headless~),
    diagnostics=IosDiagnosticsDriver::new(headless~),
    compliance=IosComplianceDriver::new(headless~),
    extensions=IosExtensionsDriver::new(headless~),
    recorder=IosRecorderDriver::new(headless~),
    launcher=IosLauncherDriver::new(headless~),
    pim=IosPimDriver::new(headless~),
    health=IosHealthDriver::new(headless~),
    device=IosDeviceDriver::new(headless~),
    print_pdf=IosPrintPdfDriver::new(headless~),
    gameservices=ios_game_services_driver(headless~),
    webrtc=ios_web_rtc_driver(headless~),
    maps=IosMapsDriver::new(headless~),
    photos=IosPhotosDriver::new(headless~),
    imageedit=ios_image_edit_driver(headless~),
    analytics=IosAnalyticsDriver::new(headless~),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=IosCompanionDriver::new(headless~),
    transport=Some(caps),
  )
}
