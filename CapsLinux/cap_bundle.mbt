///|
/// Unified Linux `NativeCapBundle` factory isolated in `CapsLinux`
/// so headless core retains strictly <= 5 `DT_NEEDED`.

///|
pub impl @caps_bundle.KvStorageDriver for LinuxCapBridge with fn kv_get(self, k) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for LinuxCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.KvStorageDriver for LinuxCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for LinuxCapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.KvStorageDriver for LinuxCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.SecretStoreDriver for LinuxCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.SecretStoreDriver for LinuxCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.SecretStoreDriver for LinuxCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn net_cancel(self, h) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_consume(self, r) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for LinuxCapBridge with fn io_bytes(self, x) {
  self.io_bytes(x)
}

///|
fn linux_fs_disk_ops() -> @caps_fs.FsDiskOps {
  {
    ensure_dir: linux_fs_ensure_dir,
    read_all: linux_fs_read_all,
    read_at: Some(linux_fs_read_at),
    write_all: linux_fs_write_all,
    stat: linux_fs_stat,
    list: None,
    remove: fn(p, _recursive) { linux_fs_remove(p) },
    rename: linux_fs_rename,
  }
}

///|
pub fn linux_cap_bundle(
  caps : LinuxCapBridge,
  headless~ : Bool = false,
  app_name~ : String = "app",
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  parent_provider~ : () -> @Gtk.Window? = fn() { None },
  scope_provider~ : () -> @LinuxRuntime.AsyncScope? = fn() { None },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let clipboard : &@caps_clipboard.ClipboardDriver = LinuxClipboardDriver::new(
    caps,
  )
  let eff_wake_fn = fn() {
    wake_fn()
    (caps.wake)()
  }
  let eff_parent_provider = fn() {
    match parent_provider() {
      Some(w) => Some(w)
      None => (caps.window_fn)()
    }
  }
  let eff_scope_provider = fn() {
    match scope_provider() {
      Some(s) => Some(s)
      None => caps.scope_ref.val
    }
  }
  let dialog = LinuxDialogDriver::new(
    headless~,
    parent_provider=eff_parent_provider,
    scope_provider=eff_scope_provider,
  )
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    (
      @cap_session.DialogBackedFilePanel::new(
        dialog,
        disk=linux_fs_disk_ops(),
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
        platform: "linux",
        arch: "arm64",
        hostname: caps.sys_hostname(),
        locale: caps.sys_locale(),
        os_version: "Linux",
        cpu_count: caps.sys_cpu_count(),
      }
    },
    dirty_ref~,
    wake_fn=eff_wake_fn,
  )
  let audio_out = LinuxAudioOutputDriver::new(app_name~)
  let audio_codec = linux_audio_codec()
  let audio_input = linux_audio_input_driver(app_name~)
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
    window_manager=LinuxWindowManager::new(
      parent_provider=eff_parent_provider,
      fallback_width=width,
      fallback_height=height,
    ),
    tray=LinuxTrayDriver::new(
      headless~,
      scope_provider=eff_scope_provider,
      wake=eff_wake_fn,
    ),
    hotkeys=LinuxHotkeyDriver::new(
      headless~,
      scope_provider=eff_scope_provider,
      wake=eff_wake_fn,
    ),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=LinuxCryptoDriver::new(headless~),
    dialog~,
    notification=LinuxNotificationDriver::new(app_name~),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=LinuxSqliteDriver::new(),
    pty=LinuxPtyDriver::new(headless~),
    clipboard~,
    app_links~,
    single_instance=LinuxSingleInstanceDriver::new(headless~),
    login_item=LinuxLoginItemDriver::new(headless~),
    menu=LinuxMenuDriver::new(headless~, parent_provider=eff_parent_provider),
    camera=LinuxCameraDriver::new(headless~),
    biometrics=LinuxBiometricsDriver::new(),
    haptics=@caps_haptics.NoopHapticsDriver::new(),
    share=LinuxShareDriver::new(headless~),
    process=LinuxProcessDriver::new(headless~),
    netproxy=LinuxNetProxyDriver::new(headless~),
    discovery=LinuxDiscoveryDriver::new(headless~),
    permissions=LinuxPermissionDriver::new(headless~),
    sensors=LinuxSensorDriver::new(headless~),
    eyedropper=LinuxEyedropperProvider::new(headless~),
    updater=linux_updater_driver(headless~),
    location=LinuxLocationDriver::new(headless~),
    auth=LinuxAuthDriver::new(headless~),
    bluetooth=LinuxBleDriver::new(headless~),
    nfc=LinuxNfcDriver::new(headless~),
    power=LinuxPowerDriver::new(headless~),
    background=LinuxBackgroundDriver::new(headless~),
    speech=LinuxSpeechDriver::new(headless~),
    now_playing=LinuxNowPlayingDriver::new(headless~),
    vision=LinuxVisionDriver::new(headless~),
    gamepad=LinuxGamepadDriver::new(headless~),
    cloud_sync=LinuxCloudSyncDriver::new(headless~),
    diagnostics=LinuxDiagnosticsDriver::new(headless~, app_id=app_name),
    compliance=LinuxComplianceDriver::new(headless~),
    extensions=LinuxExtensionsDriver::new(headless~, app_id=app_name),
    recorder=LinuxRecorderDriver::new(headless~),
    launcher=LinuxLauncherDriver::new(headless~),
    pim=LinuxPimDriver::new(headless~),
    health=LinuxHealthDriver::new(headless~),
    device=LinuxDeviceDriver::new(headless~),
    print_pdf=LinuxPrintPdfDriver::new(headless~),
    gameservices=LinuxGameServicesDriver::new(headless~),
    webrtc=LinuxWebRtcDriver::new(headless~),
    maps=LinuxMapsDriver::new(headless~),
    photos=LinuxPhotosDriver::new(headless~),
    imageedit=LinuxImageEditDriver::new(headless~),
    analytics=LinuxAnalyticsDriver::new(headless~, app_id=app_name),
    recent_docs=LinuxRecentDocsDriver::new(headless~),
    kv_storage=Some(caps),
    secret_store=Some(caps),
    net_io=Some(caps),
    file_panel_factory=Some(make_file_panel),
  )
}
