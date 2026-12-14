///|
/// Unified macOS `NativeCapBundle` factory wiring real AppKit / Security /
/// AudioToolbox / WebKit / AVFoundation / Sqlite3 / PosixPty drivers.

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn kv_get(
  self,
  k,
) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn net_cancel(
  self,
  h,
) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_consume(
  self,
  r,
) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn io_bytes(
  self,
  x,
) {
  self.io_bytes(x)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_open(
  self,
  m,
) {
  self.file_panel_open(m)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_save(
  self,
  m,
) {
  self.file_panel_save(m)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_info(
  self,
) {
  self.file_panel_info()
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_read_bytes(
  self,
  i,
  o,
  l,
) {
  self.file_panel_read_bytes(i, o, l)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_write(
  self,
  i,
  o,
  s,
) {
  self.file_panel_write(i, o, s)
}

///|
pub impl @caps_bundle.CoreCapTransport for MacosCapBridge with fn file_panel_poll_done(
  self,
) {
  self.file_panel_poll_done()
}

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_get(
  self,
  k,
) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.SecretStoreDriver for MacosCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.SecretStoreDriver for MacosCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.SecretStoreDriver for MacosCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_cancel(
  self,
  h,
) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_consume(
  self,
  r,
) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_bytes(
  self,
  x,
) {
  self.io_bytes(x)
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_open(
  self,
  m,
) {
  self.file_panel_open(m)
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_save(
  self,
  m,
) {
  self.file_panel_save(m)
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_info(
  self,
) {
  self.file_panel_info()
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_read_bytes(
  self,
  i,
  o,
  l,
) {
  self.file_panel_read_bytes(i, o, l)
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_write(
  self,
  i,
  o,
  s,
) {
  self.file_panel_write(i, o, s)
}

///|
pub impl @caps_bundle.FilePanelDriver for MacosCapBridge with fn file_panel_poll_done(
  self,
) {
  self.file_panel_poll_done()
}

///|
pub fn macos_cap_bundle(
  caps : MacosCapBridge,
  headless~ : Bool = false,
  width~ : Double = 720.0,
  height~ : Double = 480.0,
  scale~ : Double = 1.0,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  window_fn~ : () -> @AppKit.NSWindow? = fn() { None },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let clipboard : &@caps_clipboard.ClipboardDriver = MacosClipboardDriver::new(
    headless~,
  )
  let core = @caps_bundle.CoreCapHooks::from_drivers(
    kv=caps,
    secrets=caps,
    net_io=caps,
    file_panel=caps,
    clipboard~,
    sys_info=fn() {
      {
        platform: "macos",
        arch: caps.sys_arch(),
        hostname: caps.sys_hostname(),
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: caps.sys_cpu_count(),
      }
    },
    dirty_ref~,
    wake_fn~,
  )
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=MacosWindowManager::new(
      headless~,
      fallback_width=width,
      fallback_height=height,
      fallback_scale=scale,
    ),
    tray=MacosTrayDriver::new(headless~, wake=wake_fn),
    hotkeys=MacosHotkeyDriver::new(wake=wake_fn),
    audio=MacosAudioOutputDriver::new(headless~),
    audio_codec=Some(macos_audio_codec()),
    audio_input=Some(macos_audio_input_driver(headless~)),
    crypto=MacosCryptoDriver::new(),
    dialog=MacosDialogDriver::new(headless~, window_fn~),
    notification=MacosNotificationDriver::new(headless~),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AppleSqliteDriver::new(),
    pty=MacosPtyDriver::new(headless~),
    clipboard~,
    app_links~,
    single_instance=MacosSingleInstanceDriver::new(headless~),
    login_item=MacosLoginItemDriver::new(headless~),
    menu=MacosMenuDriver::new(headless~, window_fn~),
    camera=MacosCameraDriver::new(headless~),
    biometrics=MacosBiometricsDriver::new(headless~),
    haptics=MacosHapticsDriver::new(headless~),
    share=MacosShareDriver::new(headless~),
    process=MacosProcessDriver::new(headless~),
    netproxy=MacosNetProxyDriver::new(),
    discovery=MacosDiscoveryDriver::new(headless~),
    permissions=MacosPermissionDriver::new(headless~),
    sensors=MacosSensorDriver::new(headless~),
    eyedropper=MacosEyedropperProvider::new(headless~),
    updater=macos_updater_driver(headless~),
    iap=MacosIapDriver::new(headless~),
    push=MacosPushDriver::new(headless~),
    location=macos_location_driver(headless~),
    auth=MacosAuthDriver::new(headless~),
    bluetooth=macos_ble_driver(headless~),
    nfc=MacosNfcDriver::new(headless~),
    power=MacosPowerDriver::new(headless~),
    background=MacosBackgroundDriver::new(headless~),
    speech=macos_speech_driver(headless~),
    now_playing=macos_now_playing_driver(headless~),
    vision=macos_vision_driver(headless~),
    gamepad=macos_gamepad_driver(headless~),
    cloud_sync=macos_cloud_sync_driver(headless~),
    diagnostics=MacosDiagnosticsDriver::new(headless~),
    compliance=MacosComplianceDriver::new(headless~),
    extensions=MacosExtensionsDriver::new(headless~),
    recorder=MacosRecorderDriver::new(headless~),
    launcher=MacosLauncherDriver::new(headless~),
    pim=MacosPimDriver::new(headless~),
    health=MacosHealthDriver::new(headless~),
    device=MacosDeviceDriver::new(headless~),
    print_pdf=MacosPrintPdfDriver::new(headless~),
    gameservices=macos_game_services_driver(headless~),
    webrtc=macos_web_rtc_driver(headless~),
    maps=MacosMapsDriver::new(headless~),
    photos=MacosPhotosDriver::new(headless~),
    imageedit=macos_image_edit_driver(headless~),
    analytics=MacosAnalyticsDriver::new(headless~),
    recent_docs=MacosRecentDocsDriver::new(headless~),
    kv_storage=Some(caps),
    secret_store=Some(caps),
    net_io=Some(caps),
    file_panel=Some(caps),
  )
}
