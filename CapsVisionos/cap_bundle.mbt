///|
/// Unified visionOS `NativeCapBundle` factory (`visionos_cap_bundle`).
///
/// Reuses all 10 shared `@apple_common` ecosystem drivers, configures
/// `DeviceFormFactor::Headset` and `BiometricKind::OpticId`, and mounts honest
/// unsupported / no-op drivers for `nfc`, `companion`, `haptics`, `pty`,
/// `process`, `tray`, `hotkeys`, `menu`, and `eyedropper` when `headless == false`.

///|
/// True when `UIKit` runtime classes are present in this process.
pub fn is_uikit_available() -> Bool {
  @UIKit.is_uikit_available()
}

///|
fn visionos_core_cap_hooks(
  app_id : String,
  device : VisionOsDeviceDriver,
  clipboard : &@caps_clipboard.ClipboardDriver,
) -> @caps_bundle.CoreCapHooks {
  let kv_pref = "holt.visionos.kv.\{app_id}."
  let kc_service = "holt.visionos.\{app_id}"
  {
    clipboard_read: fn() { clipboard.read_text() },
    clipboard_write: fn(s) { clipboard.write_text(s) },
    kv_get: fn(k) {
      @Foundation.NSUserDefaults::standard_user_defaults().get_string(
        kv_pref + k,
      )
    },
    kv_set: fn(k, v) {
      @Foundation.NSUserDefaults::standard_user_defaults().set_string(
        v,
        kv_pref + k,
      )
    },
    kv_remove: fn(k) {
      @Foundation.NSUserDefaults::standard_user_defaults().remove(kv_pref + k)
    },
    secret_get: fn(k) {
      try {
        match @Security.keychain_get(kc_service, k) {
          Some(b) => Some(@utf8.decode_lossy(b[:]))
          None => None
        }
      } catch {
        _ => None
      }
    },
    secret_set: fn(k, v) {
      try {
        @Security.keychain_set(kc_service, k, @utf8.encode(v))
        true
      } catch {
        _ => false
      }
    },
    secret_delete: fn(k) {
      @Security.keychain_delete(kc_service, k) catch {
        _ => false
      }
    },
    sys_info: fn() {
      let id = @caps_device.DeviceDriver::device_identity(device)
      let locale = @Foundation.current_locale_identifier()
      let cpu_count = @Foundation.NSProcessInfo::process_info()
        .processor_count()
        .to_int()
        .max(1)
      {
        platform: "visionos",
        arch: "arm64",
        hostname: id.device_name,
        locale: if locale != "" {
          locale
        } else {
          "en-US"
        },
        os_version: id.os_version,
        cpu_count,
      }
    },
    http_request: fn(url, meth, hdrs, body, cb) {
      match @Foundation.NSURL::parse(url) {
        None => cb(Err("visionos http_request: invalid url \{url}"))
        Some(ns_url) => {
          let req = @Foundation.NSMutableURLRequest::new_with_url(ns_url)
          req.set_http_method(if meth != "" { meth } else { "GET" })
          for pair in hdrs {
            req.set_value(
              Some(@Foundation.NSString::of(pair.1)),
              for_http_header_field=pair.0,
            )
          }
          if body.length() > 0 {
            req.set_http_body(Some(@Foundation.NSData::from_bytes(body)))
          }
          let task = @apple_common.main_queue_url_session().data_task_with_request_completion_handler(
            req.as_nsurlrequest(),
            fn(data_opt, resp_opt, err_opt) {
              match err_opt {
                Some(err) => cb(Err("\{err}"))
                None => {
                  let status : Int32 = match resp_opt {
                    Some(r) =>
                      match @Foundation.NSHTTPURLResponse::cast(r) {
                        Some(http) => http.status_code().to_int()
                        None => 200
                      }
                    None => 200
                  }
                  let bytes = match data_opt {
                    Some(d) => d.to_bytes()
                    None => b""
                  }
                  cb(Ok((status, bytes)))
                }
              }
            },
          )
          task.as_nsurlsessiontask().resume_()
        }
      }
    },
    pick_open_file: fn(cb) { cb(None) },
    pick_save_file: fn(_def, cb) { cb(None) },
    poll_tasks: fn() { () },
    has_pending: fn() { false },
    env_var: fn(name) { @env.get_env_var(name) },
    sandbox_backend: fn(root_dir) {
      if root_dir == "" || root_dir == ":memory:" {
        @caps_fs.mem_fs_backend()
      } else {
        @caps_fs.native_jailed_fs_backend(root_dir)
      }
    },
  }
}

///|
/// Build the unified visionOS `NativeCapBundle`.
pub fn visionos_cap_bundle(
  headless~ : Bool = false,
  app_id~ : String = "dev.holt.visionos",
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let runtime_available = is_uikit_available()
  let device = VisionOsDeviceDriver::new(headless~)
  let clipboard : &@caps_clipboard.ClipboardDriver = VisionOsClipboardDriver::new(
    headless~,
  )
  let core = if headless {
    @caps_bundle.CoreCapHooks::memory(
      platform="visionos",
      arch="arm64",
      hostname="apple-vision-headless",
      locale="en-US",
      os_version="visionOS",
      cpu_count=8,
    )
  } else {
    visionos_core_cap_hooks(app_id, device, clipboard)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=VisionOsWindowManager::new(headless~),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=@caps_audio.NullAudioOutputDriver::new(),
    audio_codec=Some(@WebAudioApple.AppleAudioCodec::new()),
    audio_input=Some(@caps_audio.NullAudioInputDriver::new()),
    crypto=VisionOsCryptoDriver::new(),
    dialog=@caps_desktop_io.NoopDialogDriver::new(),
    notification=@caps_desktop_io.NoopNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=VisionOsSqliteDriver::new(),
    pty=VisionOsUnsupportedPtyDriver::new(),
    clipboard~,
    app_links~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=VisionOsUnsupportedCameraDriver::new(),
    biometrics=VisionOsBiometricsDriver::new(headless~),
    haptics=@caps_haptics.NoopHapticsDriver::new(),
    share=VisionOsUnsupportedShareDriver::new(),
    process=VisionOsUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=VisionOsUnsupportedDiscoveryDriver::new(),
    permissions=VisionOsPermissionDriver::new(headless~),
    single_instance=VisionOsSingleInstanceDriver::new(),
    login_item=VisionOsUnsupportedLoginItemDriver::new(),
    sensors=@caps_sensors.NoopSensorDriver::new(),
    eyedropper=@caps_desktop_io.NoopEyedropperProvider::new(
      reason="eyedropper is unsupported on visionOS",
    ),
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=VisionOsIapDriver::new(headless~),
    push=VisionOsPushDriver::new(headless~),
    location=@apple_common.AppleLocationDriver::new(
      headless~,
      runtime_available~,
    ),
    auth=VisionOsAuthDriver::new(headless~),
    bluetooth=@apple_common.AppleBleDriver::new(headless~, runtime_available~),
    nfc=VisionOsUnsupportedNfcDriver::new(),
    power=VisionOsPowerDriver::new(headless~),
    background=VisionOsUnsupportedBackgroundDriver::new(),
    speech=@apple_common.AppleSpeechDriver::new(headless~, runtime_available~),
    now_playing=@apple_common.AppleNowPlayingDriver::new(
      headless~,
      runtime_available~,
    ),
    vision=@apple_common.AppleVisionDriver::new(headless~, runtime_available~),
    gamepad=@apple_common.AppleGamepadDriver::new(headless~, runtime_available~),
    cloud_sync=@apple_common.AppleCloudSyncDriver::new(
      headless~,
      runtime_available~,
    ),
    diagnostics=VisionOsDiagnosticsDriver::new(headless~),
    compliance=VisionOsComplianceDriver::new(headless~),
    extensions=VisionOsUnsupportedExtensionsDriver::new(),
    recorder=VisionOsUnsupportedRecorderDriver::new(),
    launcher=@caps_desktop_io.NoopLauncherDriver::new(),
    pim=VisionOsUnsupportedPimDriver::new(),
    health=VisionOsUnsupportedHealthDriver::new(),
    device~,
    print_pdf=VisionOsUnsupportedPrintPdfDriver::new(),
    gameservices=@apple_common.AppleGameServicesDriver::new(
      headless~,
      runtime_available~,
    ),
    webrtc=@apple_common.AppleWebRtcDriver::new(headless~),
    maps=VisionOsUnsupportedMapsDriver::new(),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit=@apple_common.AppleImageEditDriver::new(headless~),
    analytics=VisionOsAnalyticsDriver::new(headless~),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
  )
}
