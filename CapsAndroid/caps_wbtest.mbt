///|
test "Slice AE Android Crypto & Notification drivers" {
  let sess = @caps_crypto.CryptoSession::new(
    AndroidCryptoDriver::new(headless=true),
  )
  assert_eq(sess.get_random_values(32).length(), 32)
  let notif = @caps_desktop_io.NotificationHost::new(
    AndroidNotificationDriver::new(),
  )
  notif.show({
    id: "and-n1",
    title: "Hello",
    body: "Android",
    subtitle: None,
    silent: false,
    actions: [],
  })
  assert_eq(notif.active_count(), 1)
  notif.close_all()
  assert_eq(notif.active_count(), 0)
}

///|
test "Slice AM Android DialogDriver, Bitmap RGBA conversion, and RFC6455 WebSocket" {
  let dlg = @caps_desktop_io.DialogHost::new(
    AndroidDialogDriver::new(headless=true),
  )
  assert_eq(
    dlg.open_file({
      title: "Open",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    None,
  )

  let rgba = Bytes::from_array([
    b'\x12', b'\x34', b'\x56', b'\xfe', b'\xab', b'\xcd', b'\xef', b'\x7f',
  ])
  assert_true(and_rgba_to_argb_ints(0, 1, rgba) is None)
  assert_true(and_rgba_to_argb_ints(2, 2, rgba) is None)
  let ints = and_rgba_to_argb_ints(2, 1, rgba).unwrap()
  assert_eq(ints.length(), 2)
  assert_eq(and_argb_ints_to_rgba(2, 1, ints), Some(rgba))

  let caps = AndroidCapBridge::new()
  assert_false(caps.clipboard_has_image())
  assert_true(caps.clipboard_write_rgba(2, 1, rgba))
  assert_true(caps.clipboard_has_image())
  assert_eq(caps.clipboard_read_rgba(), Some((2, 1, rgba)))

  assert_eq(
    and_parse_ws_url("ws://localhost:8080/live?token=1"),
    Some({
      secure: false,
      host: "localhost",
      port: 8080,
      path: "/live?token=1",
    }),
  )
  assert_eq(
    and_parse_ws_url("wss://api.example.com/ws"),
    Some({ secure: true, host: "api.example.com", port: 443, path: "/ws", }),
  )
  assert_eq(and_parse_ws_url("https://api.example.com"), None)

  let msg = b"hello app ws"
  let frame = and_ws_encode_frame(0x1, msg, b"\x01\x02\x03\x04")
  let decoded = and_ws_decode_frame(frame)
  assert_eq(decoded, Some((true, 0x1, msg, frame.length())))

  let big = Bytes::make(300, b'\x42')
  let big_frame = and_ws_encode_frame(0x2, big, b"\xaa\xbb\xcc\xdd")
  assert_eq(
    and_ws_decode_frame(big_frame),
    Some((true, 0x2, big, big_frame.length())),
  )

  let hs = and_ws_build_handshake(
    "echo.example.com",
    443,
    true,
    "/chat",
    "dGhlIHNhbXBsZSBub25jZQ==",
    ["json"],
    [("X-App", "app")],
  )
  let hs_str = @utf8.decode_lossy(hs[:])
  assert_true(hs_str.contains("GET /chat HTTP/1.1"))
  assert_true(hs_str.contains("Sec-WebSocket-Protocol: json"))
  assert_eq(and_ws_http_header_end(hs), Some(hs.length()))

  assert_eq(caps.io_open("http", "ws://localhost:8080", ""), -1)
  assert_eq(caps.io_poll(), None)
  caps.io_consume(1)
  assert_eq(caps.io_bytes(1), None)
}

///|
test "Android Wave 2 Material3, predictive back, biometrics, and NsdManager headless paths" {
  let light = Material3Spec::default()
  let dark = Material3Spec::default(dark=true)
  assert_true(light.primary_argb != dark.primary_argb)
  let back = AndroidPredictiveBack::new(enabled=true)
  assert_false(back.in_gesture)
  let bio = AndroidBiometricsDriver::new(headless=true)
  assert_eq(
    @caps_biometrics.BiometricDriver::authenticate(bio, "unlock"),
    @caps_biometrics.BiometricAuthResult::Authenticated,
  )
  let disc = AndroidDiscoveryDriver::new(headless=true)
  assert_true(@caps_discovery.DiscoveryDriver::is_supported(disc))

  let sdrv = AndroidSensorDriver::new(headless=true)
  let sh = @caps_sensors.SensorHost::new(sdrv)
  assert_true(sh.is_supported(@caps_sensors.Magnetometer))
  sdrv.push_simulated_sample(
    @caps_sensors.default_simulated_sample(@caps_sensors.Magnetometer),
  )
  sh.start(@caps_sensors.Magnetometer) catch {
    err => fail("\{err}")
  }
  assert_eq(sh.poll_kind(@caps_sensors.Magnetometer).length(), 1)
  assert_eq(sh.stop_all(), 1)
  assert_false(
    @caps_desktop_io.EyedropperProvider::is_supported(
      android_eyedropper_provider(),
    ),
  )
  assert_true(
    @caps_updater.UpdaterDriver::is_supported(android_updater_driver()),
  )
}

///|
test "Android 0.1.9 system caps and JS-bundle-only OTA policy" {
  let caps = AndroidCapBridge::new(app_id="app.example.test")
  let bundle = android_cap_bundle(caps, headless=true)
  assert_true(@caps_haptics.HapticsDriver::is_supported(bundle.haptics))
  assert_true(
    @caps_haptics.HapticsDriver::trigger(
      bundle.haptics,
      @caps_haptics.HapticStyle::Selection,
    ),
  )
  assert_true(@caps_share.ShareDriver::is_supported(bundle.share))
  assert_eq(
    @caps_netproxy.ProxyResolverDriver::resolve_os_proxy(
      bundle.netproxy,
      "https://example.com",
    ).scheme,
    @caps_netproxy.ProxyScheme::Direct,
  )
  assert_true(@caps_camera.CameraDriver::is_supported(bundle.camera))
  assert_eq(
    @caps_permissions.PermissionDriver::check_status(
      bundle.permissions,
      @caps_permissions.PermissionKind::Camera,
    ),
    @caps_permissions.PermissionStatus::NotDetermined,
  )

  // Google Play policy: allow .jsbundle / .hbc only; reject .dex/.jar/.so/.apk/.aab
  assert_true(
    is_allowed_android_ota_url("https://cdn.example.com/app.jsbundle"),
  )
  assert_true(is_allowed_android_ota_url("https://cdn.example.com/app.hbc?v=2"))
  assert_false(is_allowed_android_ota_url("https://cdn.example.com/patch.dex"))
  assert_false(is_allowed_android_ota_url("https://cdn.example.com/libapp.so"))
  assert_false(is_allowed_android_ota_url("https://cdn.example.com/app.apk"))
  assert_false(is_allowed_android_ota_url("https://cdn.example.com/app.aab"))
  assert_false(is_allowed_android_ota_url("https://cdn.example.com/plugin.jar"))

  let mem_fs = @caps_updater.MemoryUpdaterFs::new()
  let ota = android_updater_driver(ota_dir="/tmp/app-ota-test", fs=mem_fs)
  let payload = b"CAPS\x01\x00\x00\x00payload"
  let digest = @caps_updater.sha256_hex(payload)
  let installed = @caps_updater.UpdaterDriver::install_update(
    ota, digest, "https://cdn.example.com/v2/app.jsbundle", payload,
  ) catch {
    err => fail("valid .jsbundle OTA failed: \{err}")
  }
  assert_eq(installed, "/tmp/app-ota-test/current.jsbundle")
  assert_eq(ota.install_count(), 1)
  assert_eq(ota.last_bundle_path(), Some("/tmp/app-ota-test/current.jsbundle"))
  assert_true(
    @caps_updater.UpdaterFs::exists(
      mem_fs, "/tmp/app-ota-test/current.jsbundle",
    ),
  )

  let mut rejected_dex = false
  ignore(
    @caps_updater.UpdaterDriver::install_update(
      ota, digest, "https://cdn.example.com/evil.dex", payload,
    ),
  ) catch {
    @caps_updater.UpdaterError::Unsupported(_) => rejected_dex = true
    other => fail("expected Unsupported for .dex, got \{other}")
  }
  assert_true(rejected_dex)
}

///|
test "Android async permissions, SAF file panel lifecycle, Billing IAP, and Push caps" {
  // 1. Async permission callback flow on host fallback
  let perm_drv = AndroidPermissionDriver::new(headless=true)
  let flow = @caps_permissions.PermissionFlow::new("CapsAndroid", perm_drv)
  let mut perm_st = @caps_permissions.PermissionStatus::Denied
  flow.request_async(@caps_permissions.PermissionKind::Camera, fn(st) {
    perm_st = st
  })
  assert_eq(perm_st, @caps_permissions.PermissionStatus::Granted)

  // 2. Android SAF file panel open -> info -> read_bytes -> write lifecycle via CapSession + DialogBackedFilePanel
  let caps = AndroidCapBridge::new()
  caps.simulate_file_panel_pick(
    path="content://com.android.providers.downloads/document/42",
    name="notes.txt",
    data=b"hello-saf",
  )
  let sess = @cap_session.CapSession::new(
    android_cap_bundle(caps, headless=false),
  )
  assert_eq(
    sess.dispatch("files", "open", [Str("{}")]),
    Ok(Str("{\"opened\":true}")),
  )
  match sess.dispatch("files", "info", []) {
    Ok(Str(info)) =>
      assert_true(
        info.contains("content://com.android.providers.downloads/document/42") &&
        info.contains("\"name\":\"notes.txt\"") &&
        info.contains("\"size\":9"),
      )
    _ => fail("expected files.info json")
  }
  assert_eq(
    sess.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(5.0)]),
    Ok(ExternalBytes(b"hello")),
  )
  assert_eq(
    sess.dispatch("files", "write", [Number(0.0), Number(0.0), Str("updated")]),
    Ok(Int(7)),
  )
  assert_eq(
    sess.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(7.0)]),
    Ok(ExternalBytes(b"updated")),
  )
  sess.close()

  // 3. Google Play Billing IAP driver + NativeCapBundle mount
  let billing = AndroidBillingDriver::new(headless=true)
  billing.register_mock_product({
    id: "pro_unlock",
    title: "Pro Unlock",
    description: "Lifetime pro features",
    formatted_price: "$9.99",
    price_micros: 9990000L,
    currency_code: "USD",
    kind: @caps_iap.IapProductKind::NonConsumable,
  })
  let iap_host = @caps_iap.IapHost::new(billing)
  assert_true(iap_host.is_available())
  let mut buy_tok = ""
  iap_host.launch_purchase("pro_unlock", fn(p) { buy_tok = p.purchase_token })
  assert_true(buy_tok.length() > 0)
  let mut acked = false
  iap_host.acknowledge_purchase(buy_tok, fn(res) { acked = res is Ok(_) })
  assert_true(acked)

  // 4. Android Push driver (channels + token bridge + incoming + local delivery)
  let push = AndroidPushDriver::new(headless=true)
  let push_host = @caps_push.PushHost::new(push)
  assert_true(push_host.is_supported())
  assert_true(
    push_host.register_channel({
      id: "chat",
      name: "Chat Messages",
      description: "Incoming messages",
      importance: @caps_push.PushChannelImportance::High,
    }),
  )
  push.notify_push_token(Ok("fcm-android-token-777"))
  let mut tok = ""
  push_host.request_token(fn(res) {
    match res {
      Ok(t) => tok = t
      Err(_) => ()
    }
  })
  assert_eq(tok, "fcm-android-token-777")
  let mut got_msg = ""
  push_host.on_message(fn(m) { got_msg = m.body })
  push.notify_push_message({
    id: "p1",
    channel_id: "chat",
    title: "Ping",
    body: "Hello Android Push",
    payload_json: "{}",
  })
  assert_eq(got_msg, "Hello Android Push")
  assert_true(
    push_host.deliver_local({
      id: "p2",
      channel_id: "chat",
      title: "Local",
      body: "Local alert",
      payload_json: "{}",
    }),
  )

  // 5. Verify bundle mounts both iap_host and push_host
  let bundle = android_cap_bundle(caps, headless=true)
  assert_true(bundle.iap_host().is_available())
  assert_true(bundle.push_host().is_supported())
}

///|
test "Android ecosystem drivers (12 caps) and android_cap_bundle host accessors" {
  let caps = AndroidCapBridge::new(app_id="app.example.eco")
  let bundle = android_cap_bundle(caps, headless=true)

  // WindowManager FLAG_SECURE host safety
  assert_false(
    @caps_window.WindowManagerDriver::set_content_protection(
      bundle.window_manager,
      0,
      true,
    ),
  )

  // 1. Location + geofence transition
  let loc_drv = AndroidLocationDriver::new(headless=true)
  let loc_host = @caps_location.LocationHost::new(loc_drv)
  assert_true(loc_host.is_supported())
  let geo_events : Array[@caps_location.GeofenceEvent] = []
  loc_host.on_geofence(fn(ev) { geo_events.push(ev) })
  assert_true(
    loc_host.add_geofence({
      id: "campus",
      lat: 37.4220,
      lon: -122.0841,
      radius_m: 150.0,
    }),
  )
  loc_drv.push_location(@caps_location.Coordinates::new(37.4221, -122.0841))
  assert_eq(geo_events, [@caps_location.GeofenceEvent::Entered("campus")])

  // 2. Auth (OAuth CustomTabs fallback + Passkey)
  let auth_host = bundle.auth_host()
  assert_true(auth_host.is_supported())
  let mut oauth_cb = ""
  auth_host.start_oauth_session(
    {
      auth_url: "https://auth.example.com/authorize",
      callback_scheme: "app",
      ephemeral: true,
    },
    fn(res) {
      match res {
        Ok(u) => oauth_cb = u
        Err(_) => ()
      }
    },
  )
  assert_true(oauth_cb.has_prefix("app://callback"))

  // 3. Bluetooth LE
  let ble_drv = AndroidBleDriver::new(headless=true)
  let ble_host = @caps_bluetooth.BleHost::new(ble_drv)
  assert_true(ble_host.is_powered_on())
  ble_drv.add_peripheral(
    {
      id: "and-ble-1",
      name: "Pixel Watch",
      rssi: -48,
      service_uuids: ["180d"],
      connectable: true,
    },
    [],
  )
  let scanned : Array[String] = []
  assert_true(ble_host.start_scan(["180d"], fn(p) { scanned.push(p.id) }))
  assert_eq(scanned, ["and-ble-1"])
  ble_host.stop_scan()

  // 4. NFC + NDEF write
  let nfc_drv = AndroidNfcDriver::new(headless=true)
  let nfc_host = @caps_nfc.NfcHost::new(nfc_drv)
  assert_true(nfc_host.is_available())
  let mut tag_uid = ""
  assert_true(
    nfc_host.start_session("Tap NFC tag", fn(t) { tag_uid = t.uid_hex }),
  )
  assert_true(
    nfc_drv.simulate_tag_detected({
      uid_hex: "04CAFEBABE",
      techs: ["Ndef", "IsoDep"],
      records: [@caps_nfc.NdefRecordKind::Uri("https://example.com")],
      writable: true,
      max_bytes: 128,
    }),
  )
  assert_eq(tag_uid, "04CAFEBABE")
  let mut nfc_wrote = false
  nfc_host.write_ndef(
    "04CAFEBABE",
    [@caps_nfc.NdefRecordKind::Text("en", "App")],
    fn(res) { nfc_wrote = res is Ok(_) },
  )
  assert_true(nfc_wrote)
  nfc_host.stop_session()

  // 5. Power + WakeLock
  let power_host = bundle.power_host()
  assert_true(power_host.is_online())
  assert_true(
    power_host.set_keep_awake(@caps_power.WakeLockKind::Display, true),
  )
  assert_true(power_host.is_keep_awake(@caps_power.WakeLockKind::Display))
  assert_true(power_host.set_keep_awake(@caps_power.WakeLockKind::System, true))
  assert_true(power_host.is_keep_awake(@caps_power.WakeLockKind::System))

  // 6. Background tasks
  let bg_host = bundle.background_host()
  assert_true(bg_host.is_supported())
  assert_true(
    bg_host.schedule_periodic(
      @caps_background.PeriodicTaskSpec::new("sync", 900L),
    )
    is Ok(_),
  )
  assert_true(bg_host.cancel_periodic("sync"))

  // 7. Speech STT + TTS
  let speech_drv = AndroidSpeechDriver::new(headless=true)
  let speech_host = @caps_speech.SpeechHost::new(speech_drv)
  assert_true(speech_host.is_stt_available())
  assert_true(speech_host.is_tts_available())
  let mut heard = ""
  assert_true(
    speech_host.start_stt(@caps_speech.SttOptions::new(), fn(tr) {
      heard = tr.text
    })
    is Ok(_),
  )
  assert_true(
    speech_drv.simulate_transcript({
      text: "hello android",
      is_final: true,
      confidence: 0.96,
    }),
  )
  assert_eq(heard, "hello android")
  speech_host.stop_stt()
  assert_true(
    speech_host.speak(@caps_speech.TtsSpeakSpec::new("Speaking")) is Ok(_),
  )

  // 8. NowPlaying
  let np_host = bundle.now_playing_host()
  assert_true(np_host.is_supported())
  assert_true(
    np_host.set_info(@caps_now_playing.NowPlayingInfo::new("Android Track")),
  )
  np_host.clear()

  // 9. Vision
  let vision_host = bundle.vision_host()
  assert_true(vision_host.is_supported())
  assert_true(vision_host.analyze_image(b"\x89PNG") is Ok(_))

  // 10. Gamepad
  let gp_drv = AndroidGamepadDriver::new(headless=true)
  ignore(gp_drv.connect_pad(0, "pad-0", "DualSense Wireless Controller"))
  let gp_host = @caps_gamepad.GamepadHost::new(gp_drv)
  assert_true(gp_host.is_supported())
  assert_eq(gp_host.poll_pads().length(), 1)
  assert_eq(
    gp_host.poll_pads()[0].family,
    @caps_gamepad.GamepadFamily::PlayStation,
  )

  // 11. CloudSync
  let cs_host = bundle.cloud_sync_host()
  assert_true(cs_host.is_cloud_available())
  assert_true(cs_host.kv_set("k", "v"))
  assert_eq(cs_host.kv_get("k"), Some("v"))

  // Bundle exposes all 11 ecosystem hosts cleanly
  assert_true(bundle.location_host().is_supported())
  assert_true(bundle.ble_host().is_powered_on())
  assert_true(bundle.nfc_host().is_available())
  assert_true(bundle.speech_host().is_stt_available())
  assert_true(bundle.gamepad_host().is_supported())
}

///|
test "Wave A Android honest-feedback guards off-Android (crypto, health)" {
  let crypto = @caps_crypto.CryptoSession::new(
    AndroidCryptoDriver::new(headless=false),
  )
  let rand_res : Result[Bytes, @caps_crypto.CryptoError] = Ok(
    crypto.get_random_values(16),
  ) catch {
    e => Err(e)
  }
  assert_true(rand_res is Err(_))

  let health = @caps_health.HealthHost::new(
    AndroidHealthDriver::new(headless=false),
  )
  assert_false(health.is_available())
  assert_true(
    health.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L)
    is Err(_),
  )
}

///|
test "Android CapSession files_cap_mount DialogBackedFilePanel lifecycle" {
  let caps = AndroidCapBridge::new()
  caps.simulate_file_panel_pick(
    path="content://com.android.providers.downloads/document/99",
    name="saf-notes.txt",
    data=b"hello-cap",
  )
  let woke : Ref[Bool] = { val: false, }
  let sess = @cap_session.CapSession::new(
    android_cap_bundle(caps, headless=false),
    scope=@cap_session.SessionScope::new(wake=fn() { woke.val = true }),
  )
  let events : Array[String] = []
  let unsub = sess.subscribe("filePanel", fn(pl) { events.push(pl.stringify()) })
  assert_eq(
    sess.dispatch("files", "open", [Str("{}")]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_true(woke.val)
  ignore(sess.pump_subscribers())
  assert_eq(events, ["\"ready\""])
  match sess.dispatch("files", "info", []) {
    Ok(Str(info)) =>
      assert_true(
        info.contains("\"items\":[") &&
        info.contains("content://com.android.providers.downloads/document/99") &&
        info.contains("\"name\":\"saf-notes.txt\"") &&
        info.contains("\"size\":9"),
      )
    _ => fail("expected files.info json")
  }
  assert_eq(
    sess.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(5.0)]),
    Ok(ExternalBytes(b"hello")),
  )
  assert_eq(
    sess.dispatch("files", "write", [Number(0.0), Number(0.0), Str("updated")]),
    Ok(Int(7)),
  )
  assert_eq(
    sess.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(7.0)]),
    Ok(ExternalBytes(b"updated")),
  )
  unsub()
  sess.close()
}

///|
test "Android SAF URI is_dir fallback and 64 MiB offset write guards" {
  assert_true(
    android_saf_uri_is_dir_fallback(
      "content://com.android.externalstorage.documents/tree/primary%3ADocuments",
    ),
  )
  assert_false(
    android_saf_uri_is_dir_fallback(
      "content://com.android.externalstorage.documents/tree/primary%3ADocuments/document/primary%3ADocuments%2Fnotes.txt",
    ),
  )
  assert_false(
    android_saf_uri_is_dir_fallback(
      "content://com.android.providers.downloads.documents/document/42",
    ),
  )

  let over_64m = 64L * 1024L * 1024L + 1L
  let r1 : Result[Unit, @caps_desktop_io.DesktopIoError] = Ok(
    android_validate_offset_write_bounds(over_64m, 1, None),
  ) catch {
    e => Err(e)
  }
  assert_true(r1 is Err(_))
  let r2 : Result[Unit, @caps_desktop_io.DesktopIoError] = Ok(
    android_validate_offset_write_bounds(1L, 64 * 1024 * 1024, None),
  ) catch {
    e => Err(e)
  }
  assert_true(r2 is Err(_))
  let r3 : Result[Unit, @caps_desktop_io.DesktopIoError] = Ok(
    android_validate_offset_write_bounds(1L, 4, Some(over_64m)),
  ) catch {
    e => Err(e)
  }
  assert_true(r3 is Err(_))
  android_validate_offset_write_bounds(1L, 4, Some(1024L))
}
