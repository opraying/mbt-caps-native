// ============================================================================
// 4. Unified `tvos_cap_bundle` Factory
// ============================================================================

///|
priv struct TvOsHeadlessNetIoDriver {
  last_err : Ref[String]
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn net_start(
  self,
  _meta_json,
  _body,
) {
  self.last_err.val = "headless: net transport disabled"
  -1
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn net_poll(
  _self,
) {
  None
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn net_take_buffer(
  _self,
  _h,
) {
  None
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn net_last_error(
  self,
) {
  self.last_err.val
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn has_pending_io(
  _self,
) {
  false
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_open(
  self,
  _kind,
  _url,
  _proto,
) {
  self.last_err.val = "headless: io transport disabled"
  -1
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_send_text(
  _self,
  _h,
  _txt,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_poll(_self) {
  None
}

///|
impl @caps_bundle.NetIoDriver for TvOsHeadlessNetIoDriver with fn io_bytes(
  _self,
  _x,
) {
  None
}

///|
/// Builds the unified tvOS `NativeCapBundle`:
/// - `headless == true`: mounts deterministic in-memory test drivers for
///   supported tvOS capabilities while preserving tvOS honest platform
///   invariants (no WebView, no Biometrics, no Companion, `DeviceFormFactor::Tv`,
///   10-foot 60/90pt overscan safe insets).
/// - `headless == false`: mounts real `opraying/objc2` tvOS drivers with ZERO
///   silent `Memory*Driver` fallbacks and Caches-only (`NSCachesDirectory`)
///   storage for SQLite and sandboxed filesystem writes.
pub fn tvos_cap_bundle(
  headless~ : Bool = false,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let clipboard : &@caps_clipboard.ClipboardDriver = TvOsUnsupportedClipboardDriver::new()
  let (core, kv_storage, secret_store, net_io) : (
    @caps_bundle.CoreCapHooks,
    &@caps_bundle.KvStorageDriver?,
    &@caps_bundle.SecretStoreDriver?,
    &@caps_bundle.NetIoDriver?,
  ) = if headless {
    let mem_kv = @caps_bundle.MemoryKvStorageDriver::new()
    let mem_secrets = @caps_bundle.MemorySecretStoreDriver::new()
    let mem_net_io : &@caps_bundle.NetIoDriver = (
      { last_err: Ref(""), } : TvOsHeadlessNetIoDriver)
    let mem_core = @caps_bundle.CoreCapHooks::from_drivers(
      kv=mem_kv,
      secrets=mem_secrets,
      net_io=mem_net_io,
      clipboard~,
      sys_info=fn() {
        {
          platform: "tvos",
          arch: "arm64",
          hostname: "apple-tv-headless",
          locale: "en-US",
          os_version: "tvOS",
          cpu_count: 4,
        }
      },
      dirty_ref~,
      wake_fn~,
    )
    (
      mem_core,
      Some((mem_kv : &@caps_bundle.KvStorageDriver)),
      Some((mem_secrets : &@caps_bundle.SecretStoreDriver)),
      Some(mem_net_io),
    )
  } else {
    let bridge = TvOsCapBridge::new(wake=wake_fn)
    let base_core = @caps_bundle.CoreCapHooks::from_drivers(
      kv=bridge,
      secrets=bridge,
      net_io=bridge,
      clipboard~,
      sys_info=fn() {
        {
          platform: "tvos",
          arch: "arm64",
          hostname: bridge.sys_hostname(),
          locale: bridge.sys_locale(),
          os_version: bridge.sys_os_version(),
          cpu_count: bridge.sys_cpu_count(),
        }
      },
      dirty_ref~,
      wake_fn~,
    )
    let caches_core : @caps_bundle.CoreCapHooks = {
      ..base_core,
      sandbox_backend: fn(root_dir) {
        if root_dir == "" || root_dir == ":memory:" {
          @caps_fs.mem_fs_backend()
        } else {
          @caps_fs.native_jailed_fs_backend(tvos_resolve_caches_path(root_dir))
        }
      },
    }
    (
      caches_core,
      Some((bridge : &@caps_bundle.KvStorageDriver)),
      Some((bridge : &@caps_bundle.SecretStoreDriver)),
      Some((bridge : &@caps_bundle.NetIoDriver)),
    )
  }
  let audio_out = TvOsAudioOutputDriver::new(headless~)
  let audio_codec = @WebAudioApple.AppleAudioCodec::new()
  let audio_input = @WebAudio.NullAudioInputDriver::new()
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
    window_manager=TvOsWindowManager::new(),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=TvOsCryptoDriver::new(),
    dialog=TvOsDialogDriver::new(headless~),
    notification=@caps_desktop_io.NoopNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=TvOsSqliteDriver::new(headless~),
    pty=TvOsUnsupportedPtyDriver::new(),
    clipboard~,
    app_links~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=TvOsUnsupportedCameraDriver::new(),
    biometrics=TvOsBiometricsDriver::new(headless~),
    haptics=TvOsHapticsDriver::new(headless~),
    share=TvOsUnsupportedShareDriver::new(),
    process=TvOsUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=TvOsUnsupportedDiscoveryDriver::new(),
    permissions=TvOsPermissionDriver::new(headless~),
    single_instance=TvOsSingleInstanceDriver::new(),
    login_item=TvOsUnsupportedLoginItemDriver::new(),
    sensors=@caps_sensors.NoopSensorDriver::new(),
    eyedropper=@caps_desktop_io.NoopEyedropperProvider::new(),
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=TvOsIapDriver::new(headless~),
    push=TvOsPushDriver::new(headless~),
    location=TvOsLocationDriver::new(headless~),
    auth=TvOsAuthDriver::new(headless~),
    bluetooth=TvOsBluetoothDriver::new(headless~),
    nfc=TvOsUnsupportedNfcDriver::new(),
    power=TvOsPowerDriver::new(headless~),
    background=TvOsUnsupportedBackgroundDriver::new(),
    speech=TvOsSpeechDriver::new(headless~),
    now_playing=TvOsNowPlayingDriver::new(headless~),
    vision=TvOsVisionDriver::new(headless~),
    gamepad=TvOsGamepadDriver::new(headless~),
    cloud_sync=TvOsCloudSyncDriver::new(headless~),
    diagnostics=TvOsDiagnosticsDriver::new(headless~),
    compliance=TvOsComplianceDriver::new(headless~),
    extensions=TvOsUnsupportedExtensionsDriver::new(),
    recorder=TvOsUnsupportedRecorderDriver::new(),
    launcher=@caps_desktop_io.NoopLauncherDriver::new(),
    pim=TvOsUnsupportedPimDriver::new(),
    health=TvOsUnsupportedHealthDriver::new(),
    device=TvOsDeviceDriver::new(headless~),
    print_pdf=TvOsUnsupportedPrintPdfDriver::new(),
    gameservices=TvOsGameServicesDriver::new(headless~),
    webrtc=TvOsUnsupportedWebRtcDriver::new(),
    maps=TvOsUnsupportedMapsDriver::new(),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit=TvOsImageEditDriver::new(headless~),
    analytics=TvOsAnalyticsDriver::new(headless~),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    kv_storage~,
    secret_store~,
    net_io~,
  )
}
