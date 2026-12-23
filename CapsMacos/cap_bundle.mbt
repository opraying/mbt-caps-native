///|
/// Unified macOS `NativeCapBundle` factory wiring real AppKit / Security /
/// AudioToolbox / WebKit / AVFoundation / Sqlite3 / PosixPty drivers.

///|
pub impl @caps_bundle.KvStorageDriver for MacosCapBridge with fn kv_get(self, k) {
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
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn net_cancel(self, h) {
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
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_consume(self, r) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for MacosCapBridge with fn io_bytes(self, x) {
  self.io_bytes(x)
}

///|
fn macos_fs_disk_ops() -> @caps_fs.FsDiskOps {
  {
    ensure_dir: fs_ensure_dir,
    read_all: fs_read_all,
    read_at: Some(fs_read_at),
    write_all: fs_write_all,
    stat: fs_stat,
    list: Some(fs_list),
    remove: fs_remove,
    rename: fs_rename,
  }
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
  let eff_window_fn = fn() {
    match window_fn() {
      Some(w) => Some(w)
      None => (caps.window_fn)()
    }
  }
  let eff_wake_fn = fn() {
    wake_fn()
    (caps.wake)()
  }
  let dialog = MacosDialogDriver::new(headless~, window_fn=eff_window_fn)
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    (
      @cap_session.DialogBackedFilePanel::new(
        dialog,
        disk=macos_fs_disk_ops(),
        wake~,
      ) : &@cap_session.FilePanelDriver)
  }
  let core = @caps_bundle.CoreCapHooks::from_drivers(
    kv=caps,
    secrets=caps,
    net_io=caps,
    file_panel=make_file_panel(eff_wake_fn),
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
    wake_fn=eff_wake_fn,
    utc_offset_ms=macos_utc_offset_ms,
  )
  let audio_out = MacosAudioOutputDriver::new(headless~)
  let audio_codec = macos_audio_codec()
  let audio_input = macos_audio_input_driver(headless~)
  let make_audio = fn() -> &@caps_audio.AudioGraphDriver {
    (
      @caps_audio_wa.WebAudioGraphDriver::new(
        output=audio_out,
        codec=audio_codec,
        input_driver=audio_input,
      ) : &@caps_audio.AudioGraphDriver)
  }
  let window_manager = MacosWindowManager::new(
    wake=eff_wake_fn,
    headless~,
    fallback_width=width,
    fallback_height=height,
    fallback_scale=scale,
  )
  caps.secondary_window_fn = fn(id) { window_manager.windows.get(id) }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager~,
    tray=MacosTrayDriver::new(headless~, wake=eff_wake_fn),
    hotkeys=MacosHotkeyDriver::new(wake=eff_wake_fn),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=MacosCryptoDriver::new(),
    dialog~,
    notification=MacosNotificationDriver::new(headless~, wake=eff_wake_fn),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AppleSqliteDriver::new(),
    pty=MacosPtyDriver::new(headless~),
    clipboard~,
    app_links~,
    single_instance=MacosSingleInstanceDriver::new(headless~),
    login_item=MacosLoginItemDriver::new(headless~),
    menu=MacosMenuDriver::new(
      headless~,
      window_fn=eff_window_fn,
      wake=eff_wake_fn,
    ),
    camera=MacosCameraDriver::new(headless~),
    biometrics=MacosBiometricsDriver::new(headless~),
    haptics=MacosHapticsDriver::new(headless~),
    share=MacosShareDriver::new(headless~),
    process=MacosProcessDriver::new(headless~),
    netproxy=MacosNetProxyDriver::new(),
    discovery=MacosDiscoveryDriver::new(headless~),
    permissions=MacosPermissionDriver::new(headless~, wake=eff_wake_fn),
    sensors=MacosSensorDriver::new(headless~),
    eyedropper=MacosEyedropperProvider::new(headless~, wake=eff_wake_fn),
    updater=macos_updater_driver(headless~),
    iap=MacosIapDriver::new(headless~),
    push=MacosPushDriver::new(headless~),
    location=macos_location_driver(headless~),
    auth=MacosAuthDriver::new(headless~),
    bluetooth=macos_ble_driver(headless~),
    nfc=MacosNfcDriver::new(headless~),
    power=MacosPowerDriver::new(headless~, wake=eff_wake_fn),
    background=MacosBackgroundDriver::new(headless~),
    speech=macos_speech_driver(headless~, wake=eff_wake_fn),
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
    file_panel_factory=Some(make_file_panel),
  )
}
