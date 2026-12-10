///|
/// Capability alignment for the web platform: mount implemented `*Driver`s
/// onto `NativeCapBundle`.
///
/// When `headless == false` (the default for live browser execution), EVERY
/// slot uses either a real W3C Browser API driver or an explicit honest
/// unsupported / unavailable driver — NEVER a stateful `Memory*Driver` stand-in
/// (`MemoryPermissionDriver`, `MemoryPowerDriver`, `MemoryDeviceDriver`,
/// `MemoryLoginItemDriver`, `MemorySingleInstanceDriver`) that reports fake
/// success!

///|
pub fn web_cap_bundle(
  core~ : @caps_bundle.CoreCapHooks,
  app_id~ : String = "web",
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  scale~ : Double = 1.0,
  headless~ : Bool = false,
  store~ : WebIndexedDbStore? = None,
  secrets~ : WebEncryptedSecretStore? = None,
  initial_url~ : String? = None,
  on_wake~ : () -> Unit = fn() { () },
  clipboard_driver~ : WebClipboardDriver? = None,
  power_driver~ : WebPowerDriver? = None,
  launcher_driver~ : WebLauncherDriver? = None,
  single_instance_driver~ : WebSingleInstanceDriver? = None,
  lookup_el~ : (Int32) -> @JsRuntime.Any? = web_lookup_data_node_id,
  audio_context_factory~ : ((Double, Int32) -> @caps_audio.AudioContext raise @caps_audio.AudioError)? = None,
) -> @caps_bundle.NativeCapBundle {
  let clip_drv = match clipboard_driver {
    Some(c) => c
    None => WebClipboardDriver::new()
  }
  let clipboard : &@caps_clipboard.ClipboardDriver = clip_drv
  let core = {
    ..core,
    clipboard_read: fn() { clipboard.read_text() },
    clipboard_write: fn(s) { clipboard.write_text(s) },
  }
  let eff_store = match store {
    Some(s) => s
    None => WebIndexedDbStore::new(app_id)
  }
  let eff_secrets = match secrets {
    Some(s) => s
    None => WebEncryptedSecretStore::new(app_id~, headless~)
  }
  let sqlite : &@caps_db.SqliteDriver = eff_store.sqlite_driver(headless~)
  let init_url : String? = match initial_url {
    Some(u) => Some(u)
    None => if headless { None } else { web_current_location_href() }
  }
  let dialog : &@caps_desktop_io.DialogDriver = if headless {
    (@caps_desktop_io.NoopDialogDriver::new() : &@caps_desktop_io.DialogDriver)
  } else {
    WebDialogDriver::new()
  }
  let eyedropper : &@caps_desktop_io.EyedropperProvider = if headless {
    (
      @caps_desktop_io.NoopEyedropperProvider::new() :
      &@caps_desktop_io.EyedropperProvider)
  } else {
    WebEyedropperProvider::new()
  }
  let launcher : &@caps_desktop_io.LauncherDriver = if headless {
    (
      @caps_desktop_io.NoopLauncherDriver::new() :
      &@caps_desktop_io.LauncherDriver)
  } else {
    match launcher_driver {
      Some(l) => l
      None => WebLauncherDriver::new()
    }
  }
  let permissions : &@caps_permissions.PermissionDriver = if headless {
    (
      @caps_permissions.MemoryPermissionDriver::new() :
      &@caps_permissions.PermissionDriver)
  } else {
    WebPermissionDriver::new(on_wake~)
  }
  let power : &@caps_power.PowerDriver = if headless {
    (@caps_power.MemoryPowerDriver::new() : &@caps_power.PowerDriver)
  } else {
    match power_driver {
      Some(p) => p
      None => WebPowerDriver::new(on_wake~)
    }
  }
  let device : &@caps_device.DeviceDriver = if headless {
    (@caps_device.MemoryDeviceDriver::new() : &@caps_device.DeviceDriver)
  } else {
    WebDeviceDriver::new()
  }
  let single_instance : &@caps_app_links.SingleInstanceDriver = if headless {
    (
      @caps_app_links.MemorySingleInstanceDriver::new() :
      &@caps_app_links.SingleInstanceDriver)
  } else {
    match single_instance_driver {
      Some(s) => s
      None => WebSingleInstanceDriver::new()
    }
  }
  let login_item : &@caps_app_links.LoginItemDriver = if headless {
    (
      @caps_app_links.MemoryLoginItemDriver::new() :
      &@caps_app_links.LoginItemDriver)
  } else {
    WebUnsupportedLoginItemDriver::new()
  }
  let web_bio = WebAuthnBiometricDriver::new(secrets=eff_secrets)
  let biometrics : &@caps_biometrics.BiometricDriver = if headless {
    (
      @caps_biometrics.MemoryBiometricsDriver::new(
        status=@caps_biometrics.BiometricStatus::Unavailable("web headless"),
      ) : &@caps_biometrics.BiometricDriver)
  } else {
    web_bio
  }
  let auth : &@caps_auth.AuthDriver = if headless {
    (@caps_auth.MemoryAuthDriver::new(supported=false) : &@caps_auth.AuthDriver)
  } else {
    WebAuthDriver::new(app_id~, bio=web_bio, on_wake~)
  }
  let diagnostics : &@caps_diagnostics.DiagnosticsDriver = if headless {
    (
      @caps_diagnostics.MemoryDiagnosticsDriver::new() :
      &@caps_diagnostics.DiagnosticsDriver)
  } else {
    WebDiagnosticsDriver::new(app_id~)
  }
  let location : &@caps_location.LocationDriver = if headless {
    (
      @caps_location.MemoryLocationDriver::new(supported=false) :
      &@caps_location.LocationDriver)
  } else {
    WebLocationDriver::new(on_wake~)
  }
  let share : &@caps_share.ShareDriver = if headless {
    (
      @caps_share.MemoryShareDriver::new(supported=false) :
      &@caps_share.ShareDriver)
  } else {
    WebShareDriver::new()
  }
  let haptics : &@caps_haptics.HapticsDriver = if headless {
    (@caps_haptics.NoopHapticsDriver::new() : &@caps_haptics.HapticsDriver)
  } else {
    WebHapticsDriver::new()
  }
  let now_playing : &@caps_now_playing.NowPlayingDriver = if headless {
    (
      @caps_now_playing.MemoryNowPlayingDriver::new(supported=false) :
      &@caps_now_playing.NowPlayingDriver)
  } else {
    WebNowPlayingDriver::new()
  }
  let gamepad : &@caps_gamepad.GamepadDriver = if headless {
    (
      @caps_gamepad.MemoryGamepadDriver::new(supported=false) :
      &@caps_gamepad.GamepadDriver)
  } else {
    WebGamepadDriver::new()
  }
  let speech : &@caps_speech.SpeechDriver = if headless {
    (
      @caps_speech.MemorySpeechDriver::new(
        stt_available=false,
        tts_available=false,
      ) : &@caps_speech.SpeechDriver)
  } else {
    WebSpeechDriver::new(on_wake~)
  }
  let print_pdf : &@caps_print_pdf.PrintPdfDriver = if headless {
    let pdf = @caps_print_pdf.MemoryPrintPdfDriver::new()
    pdf.set_available(false)
    (pdf : &@caps_print_pdf.PrintPdfDriver)
  } else {
    WebPrintDriver::new()
  }
  let audio_codec : &@caps_audio.AudioCodecDriver? = if headless {
    None
  } else {
    Some(@WebAudioBrowser.BrowserAudioCodec::new())
  }
  let audio_input : &@caps_audio.AudioInputDriver? = if headless {
    None
  } else {
    Some(@WebAudioBrowser.BrowserAudioInputDriver::new())
  }
  let camera : &@caps_camera.CameraDriver = if headless {
    (
      @caps_camera.MemoryCameraDriver::new(supported=false) :
      &@caps_camera.CameraDriver)
  } else {
    WebCameraDriver::new(store=eff_store, lookup_el~, on_wake~)
  }
  let sensors : &@caps_sensors.SensorDriver = if headless {
    (@caps_sensors.NoopSensorDriver::new() : &@caps_sensors.SensorDriver)
  } else {
    WebSensorDriver::new(on_wake~)
  }
  let push : &@caps_push.PushDriver = if headless {
    (@caps_push.MemoryPushDriver::new(supported=false) : &@caps_push.PushDriver)
  } else {
    WebPushDriver::new(on_wake~)
  }
  let vision : &@caps_vision.VisionDriver = if headless {
    (
      @caps_vision.MemoryVisionDriver::new(supported=false) :
      &@caps_vision.VisionDriver)
  } else {
    WebVisionDriver::new(on_wake~)
  }
  let recorder : &@caps_recorder.RecorderDriver = if headless {
    (
      @caps_recorder.MemoryRecorderDriver::new(available=false) :
      &@caps_recorder.RecorderDriver)
  } else {
    WebRecorderDriver::new(store=eff_store, on_wake~)
  }
  let webrtc : &@caps_webrtc.WebRtcDriver = if headless {
    (
      @caps_webrtc.MemoryWebRtcDriver::new(available=false) :
      &@caps_webrtc.WebRtcDriver)
  } else {
    WebRtcBrowserDriver::new(on_wake~)
  }
  let imageedit : &@caps_imageedit.ImageEditDriver = if headless {
    (
      @caps_imageedit.UnsupportedImageEditDriver::new() :
      &@caps_imageedit.ImageEditDriver)
  } else {
    WebImageEditDriver::new(store=eff_store, headless=false)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=WebWindowManager::new(
      fallback_width=width,
      fallback_height=height,
      fallback_scale=scale,
      headless~,
    ),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=WebAudioOutputDriver::new(),
    audio_codec~,
    audio_input~,
    crypto=WebCryptoDriver::new(headless~),
    dialog~,
    notification=WebNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite~,
    pty=WebUnsupportedPtyDriver::new(),
    clipboard~,
    app_links=@caps_app_links.DeepLinkHost::new(initial_url=init_url),
    single_instance~,
    login_item~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera~,
    biometrics~,
    haptics~,
    share~,
    process=WebUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=WebUnsupportedDiscoveryDriver::new(),
    permissions~,
    sensors~,
    eyedropper~,
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=@caps_iap.MemoryIapDriver::new(available=false),
    push~,
    location~,
    auth~,
    bluetooth=@caps_bluetooth.MemoryBleDriver::new(powered_on=false),
    nfc=@caps_nfc.MemoryNfcDriver::new(available=false),
    power~,
    background=@caps_background.MemoryBackgroundDriver::new(supported=false),
    speech~,
    now_playing~,
    vision~,
    gamepad~,
    cloud_sync=@caps_cloud_sync.MemoryCloudSyncDriver::new(available=false),
    diagnostics~,
    compliance=@caps_compliance.MemoryComplianceDriver::new(
      available=false,
      tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
    ),
    extensions=@caps_extensions.MemoryExtensionsDriver::new(available=false),
    recorder~,
    launcher~,
    pim=@caps_pim.MemoryPimDriver::new(available=false),
    health=@caps_health.MemoryHealthDriver::new(available=false),
    device~,
    print_pdf~,
    gameservices=@caps_gameservices.MemoryGameServicesDriver::new(
      available=false,
    ),
    webrtc~,
    maps=@caps_maps.MemoryMapsDriver::new(available=false),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit~,
    analytics=@caps_analytics.MemoryAnalyticsDriver::new(
      enabled=false,
      consent=@caps_analytics.AnalyticsConsent::all_denied(),
    ),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    audio_context_factory~,
  )
}
