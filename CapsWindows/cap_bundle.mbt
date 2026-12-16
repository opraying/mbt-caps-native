///|
/// Unified Windows `NativeCapBundle` factory wiring Win32 / Direct2D / WASAPI /
/// MediaFoundation / WebView / WinSqlite / ConPTY drivers.

///|
pub impl @caps_bundle.KvStorageDriver for Win32CapBridge with fn kv_get(self, k) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for Win32CapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.KvStorageDriver for Win32CapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for Win32CapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.KvStorageDriver for Win32CapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.SecretStoreDriver for Win32CapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.SecretStoreDriver for Win32CapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.SecretStoreDriver for Win32CapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn net_cancel(self, h) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_consume(self, r) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for Win32CapBridge with fn io_bytes(self, x) {
  self.io_bytes(x)
}

///|
fn windows_fs_disk_ops() -> @caps_fs.FsDiskOps {
  {
    ensure_dir: win_fs_ensure_dir,
    read_all: win_fs_read_all,
    read_at: Some(win_fs_read_at),
    write_all: win_fs_write_all,
    stat: win_fs_stat,
    list: Some(win_fs_list),
    remove: win_fs_remove,
    rename: win_fs_rename,
  }
}

///|
pub fn windows_cap_bundle(
  caps : Win32CapBridge,
  headless~ : Bool = false,
  window_provider~ : () -> @Winuser.Window? = fn() { None },
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  scale~ : Double = 1.0,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
  tray~ : WindowsTrayDriver? = None,
  hotkeys~ : WindowsHotkeyDriver? = None,
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let clipboard : &@caps_clipboard.ClipboardDriver = WindowsClipboardDriver::new(
    headless~,
  )
  let eff_wake_fn = fn() {
    wake_fn()
    (caps.wake)()
  }
  let eff_hwnd_provider = fn() {
    let h = hwnd_provider()
    if h != 0UL {
      h
    } else {
      (caps.hwnd_fn)()
    }
  }
  let dialog = WindowsDialogDriver::new(
    headless~,
    hwnd_provider=eff_hwnd_provider,
  )
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    (
      @cap_session.DialogBackedFilePanel::new(
        dialog,
        disk=windows_fs_disk_ops(),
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
        platform: "windows",
        arch: caps.sys_arch(),
        hostname: caps.sys_hostname(),
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: caps.sys_cpu_count(),
      }
    },
    dirty_ref~,
    wake_fn=eff_wake_fn,
  )
  let eff_tray = match tray {
    Some(t) => t
    None => WindowsTrayDriver::new(hwnd_provider=eff_hwnd_provider)
  }
  let eff_hotkeys = match hotkeys {
    Some(h) => h
    None => WindowsHotkeyDriver::new(hwnd_provider=eff_hwnd_provider)
  }
  let audio_out = WindowsAudioOutputDriver::new(allow_mock_fallback=true)
  let audio_codec = windows_audio_codec()
  let audio_input = windows_audio_input_driver(allow_mock_fallback=true)
  let make_audio = fn() -> &@caps_audio.AudioGraphDriver {
    (
      @caps_audio_wa.WebAudioGraphDriver::new(
        output=audio_out,
        codec=audio_codec,
        input_driver=audio_input,
      ) : &@caps_audio.AudioGraphDriver)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=WindowsWindowManager::new(
      fallback_width=width,
      fallback_height=height,
      fallback_scale=scale,
    ),
    tray=eff_tray,
    hotkeys=eff_hotkeys,
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=WindowsCryptoDriver::new(headless~),
    dialog~,
    notification=WindowsNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=WindowsSqliteDriver::new(),
    pty=WindowsConPtyDriver::new(headless~),
    clipboard~,
    app_links~,
    single_instance=WindowsSingleInstanceDriver::new(headless~),
    login_item=WindowsLoginItemDriver::new(headless~),
    menu=WindowsMenuDriver::new(headless~, window_provider~),
    camera=WindowsCameraDriver::new(headless~),
    biometrics=WindowsBiometricsDriver::new(headless~),
    haptics=@caps_haptics.NoopHapticsDriver::new(),
    share=WindowsShareDriver::new(headless~, hwnd_provider=eff_hwnd_provider),
    process=WindowsProcessDriver::new(headless~),
    netproxy=WindowsNetProxyDriver::new(),
    discovery=WindowsDiscoveryDriver::new(headless~),
    permissions=WindowsPermissionDriver::new(
      headless~,
      hwnd_provider=eff_hwnd_provider,
    ),
    sensors=WindowsSensorDriver::new(headless~),
    eyedropper=WindowsEyedropperProvider::new(headless~),
    updater=windows_updater_driver(headless~),
    location=WindowsLocationDriver::new(headless~),
    auth=WindowsAuthDriver::new(headless~),
    bluetooth=WindowsBleDriver::new(headless~),
    nfc=WindowsNfcDriver::new(headless~),
    power=WindowsPowerDriver::new(headless~),
    background=WindowsBackgroundDriver::new(headless~),
    speech=WindowsSpeechDriver::new(headless~),
    now_playing=WindowsNowPlayingDriver::new(headless~),
    vision=WindowsVisionDriver::new(headless~),
    gamepad=WindowsGamepadDriver::new(headless~),
    cloud_sync=WindowsCloudSyncDriver::new(headless~),
    diagnostics=WindowsDiagnosticsDriver::new(headless~),
    compliance=WindowsComplianceDriver::new(headless~),
    extensions=WindowsExtensionsDriver::new(headless~),
    recorder=WindowsRecorderDriver::new(headless~),
    launcher=WindowsLauncherDriver::new(headless~),
    pim=WindowsPimDriver::new(headless~),
    health=WindowsHealthDriver::new(headless~),
    device=WindowsDeviceDriver::new(headless~),
    print_pdf=WindowsPrintPdfDriver::new(headless~),
    gameservices=WindowsGameServicesDriver::new(headless~),
    webrtc=WindowsWebRtcDriver::new(headless~),
    maps=WindowsMapsDriver::new(headless~),
    photos=WindowsPhotosDriver::new(headless~),
    imageedit=WindowsImageEditDriver::new(headless~),
    analytics=WindowsAnalyticsDriver::new(headless~),
    recent_docs=WindowsRecentDocsDriver::new(headless~),
    kv_storage=Some(caps),
    secret_store=Some(caps),
    net_io=Some(caps),
    file_panel_factory=Some(make_file_panel),
  )
}
