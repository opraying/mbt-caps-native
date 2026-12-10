///|
/// Unified watchOS `NativeCapBundle` factory (`watchos_cap_bundle`).
///
/// - When `headless == true`: returns `@caps_bundle.NativeCapBundle::memory(platform="watchos")`
///   with `DeviceFormFactor::Watch` configured on the memory device driver (unit tests only).
/// - When `headless == false`: assembles a real watchOS `NativeCapBundle` backed by
///   `opraying/objc2` drivers (`WatchKit`, `WatchConnectivity`, `HealthKit`, `CoreLocation`,
///   `CoreBluetooth`, `AuthenticationServices`, `StoreKit`, `UserNotifications`,
///   `MediaPlayer`, `AVFAudio`, `Foundation`, `Security`, `DeviceCheck`, `ImageIO`,
///   `CoreGraphics`, `Sqlite3`, `Objc2Runtime`) and honest explicit unsupported/no-op
///   drivers for every watchOS-absent capability — ZERO `Memory*Driver` fallbacks.

///|
fn watchos_kv_prefix(app_id : String) -> String {
  "holt.watchos.kv.\{app_id}."
}

///|
fn watchos_core_cap_hooks(
  app_id : String,
  device : WatchOsDeviceDriver,
) -> @caps_bundle.CoreCapHooks {
  let kv_pref = watchos_kv_prefix(app_id)
  let kc_service = "holt.watchos.\{app_id}"
  {
    clipboard_read: fn() { "" },
    clipboard_write: fn(_s) { () },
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
        platform: "watchos",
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
        None => cb(Err("watchos http_request: invalid url \{url}"))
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
/// Builds the unified watchOS `NativeCapBundle`.
///
/// - `headless=true`: returns `NativeCapBundle::memory(platform="watchos")` with
///   `DeviceFormFactor::Watch` configured on the memory device driver (for unit tests).
/// - `headless=false`: wires native watchOS drivers over `opraying/objc2` and honest
///   explicit unsupported/no-op drivers for every watchOS-absent capability.
pub fn watchos_cap_bundle(
  headless~ : Bool = false,
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  if headless {
    let mem = @caps_bundle.NativeCapBundle::memory(platform="watchos")
    let watch_mem_device = @caps_device.MemoryDeviceDriver::new()
    watch_mem_device.set_form_factor(@caps_device.DeviceFormFactor::Watch)
    return { ..mem, device: watch_mem_device, app_links, }
  }
  let watch_device = WatchOsDeviceDriver::new()
  let core = watchos_core_cap_hooks("dev.holt.watchos", watch_device)
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=WatchOsWindowManager::new(watch_device),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=WatchOsAudioOutputDriver::new(),
    audio_codec=Some(@caps_audio.WavAudioCodecDriver::new()),
    audio_input=Some(@caps_audio.NullAudioInputDriver::new()),
    crypto=WatchOsCryptoDriver::new(),
    dialog=WatchOsUnsupportedDialogDriver::new(),
    notification=WatchOsNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=WatchOsSqliteDriver::new(),
    pty=WatchOsUnsupportedPtyDriver::new(),
    clipboard=WatchOsUnsupportedClipboardDriver::new(),
    app_links~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=WatchOsUnsupportedCameraDriver::new(),
    biometrics=WatchOsBiometricsDriver::new(),
    haptics=WatchOsHapticsDriver::new(),
    share=WatchOsUnsupportedShareDriver::new(),
    process=WatchOsUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=WatchOsUnsupportedDiscoveryDriver::new(),
    permissions=WatchOsPermissionsDriver::new(),
    single_instance=WatchOsSingleInstanceDriver::new(),
    login_item=WatchOsUnsupportedLoginItemDriver::new(),
    sensors=@apple_common.AppleMotionSensorDriver::new(headless=false),
    eyedropper=@caps_desktop_io.NoopEyedropperProvider::new(),
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=WatchOsIapDriver::new(),
    push=WatchOsPushDriver::new(),
    location=WatchOsLocationDriver::new(),
    auth=WatchOsAuthDriver::new(),
    bluetooth=WatchOsBluetoothDriver::new(),
    nfc=WatchOsUnsupportedNfcDriver::new(),
    power=WatchOsPowerDriver::new(),
    background=WatchOsBackgroundDriver::new(),
    speech=WatchOsSpeechDriver::new(),
    now_playing=WatchOsNowPlayingDriver::new(),
    vision=WatchOsUnsupportedVisionDriver::new(),
    gamepad=WatchOsUnsupportedGamepadDriver::new(),
    cloud_sync=WatchOsCloudSyncDriver::new(),
    diagnostics=WatchOsDiagnosticsDriver::new(),
    compliance=WatchOsComplianceDriver::new(),
    extensions=WatchOsExtensionsDriver::new(),
    recorder=WatchOsUnsupportedRecorderDriver::new(),
    launcher=@caps_desktop_io.NoopLauncherDriver::new(),
    pim=WatchOsUnsupportedPimDriver::new(),
    health=WatchOsHealthDriver::new(),
    device=watch_device,
    print_pdf=WatchOsUnsupportedPrintPdfDriver::new(),
    gameservices=WatchOsUnsupportedGameServicesDriver::new(),
    webrtc=WatchOsUnsupportedWebRtcDriver::new(),
    maps=WatchOsUnsupportedMapsDriver::new(),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit=WatchOsImageEditDriver::new(),
    analytics=WatchOsAnalyticsDriver::new(),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=WatchOsCompanionDriver::new(),
  )
}
