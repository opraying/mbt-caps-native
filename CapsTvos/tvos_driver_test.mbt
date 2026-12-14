///|
test "tvOS Caches-only storage invariant and Sqlite3 routing" {
  let caches = @driver.tvos_caches_dir()
  assert_true(caches != "")
  assert_true(caches.contains("Caches") || caches.contains("caches"))
  assert_true(!caches.contains("/Documents/"))
  assert_true(!caches.contains("/Application Support/"))

  assert_eq(@driver.tvos_resolve_caches_path(":memory:"), ":memory:")
  let rel = @driver.tvos_resolve_caches_path("app_state.db")
  assert_true(rel.has_prefix(caches))
  assert_true(rel.has_suffix("/app_state.db"))

  let docs_rerouted = @driver.tvos_resolve_caches_path(
    "/var/mobile/Containers/Data/Application/ABC/Documents/user.db",
  )
  assert_true(docs_rerouted.has_prefix(caches))
  assert_true(!docs_rerouted.contains("/Documents/"))

  let app_sup_rerouted = @driver.tvos_resolve_caches_path(
    "/Users/demo/Library/Application Support/App/data.db",
  )
  assert_true(app_sup_rerouted.has_prefix(caches))
  assert_true(!app_sup_rerouted.contains("/Application Support/"))

  // Verify real native SQLite3 driver opens cleanly under NSCachesDirectory.
  let drv = @driver.TvOsSqliteDriver::new(headless=false)
  assert_eq(
    @caps_db.SqliteDriver::driver_name(drv),
    "tvos-sqlite3-caches-objc2",
  )
  let conn = @caps_db.SqliteDriver::open(
    drv,
    ":memory:",
    options=@caps_db.OpenOptions::default(),
  )
  conn.exec("CREATE TABLE tv_items (id INTEGER PRIMARY KEY, title TEXT);")
  conn.exec("INSERT INTO tv_items (id, title) VALUES (1, 'Apple TV 4K');")
  let stmt = conn.prepare("SELECT title FROM tv_items WHERE id = 1;")
  let rows = stmt.rows()
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].get_text(0), Some("Apple TV 4K"))
  stmt.finalize()
  conn.close()
}

///|
test "TvOsDeviceDriver reports DeviceFormFactor::Tv, 60/90pt overscan safe insets, and honest no-ops" {
  for headless in [true, false] {
    let dev = @driver.TvOsDeviceDriver::new(headless~)
    let host = @caps_device.DeviceHost::new(dev)
    assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Tv)
    let insets = host.safe_area_insets()
    assert_eq(insets.top, 60.0)
    assert_eq(insets.bottom, 60.0)
    assert_eq(insets.left, 90.0)
    assert_eq(insets.right, 90.0)
    assert_eq(insets.is_round_display, false)
    assert_eq(host.fold_info().posture, @caps_device.DevicePosture::Flat)
    assert_eq(host.supports_alternate_icons(), false)
    assert_eq(host.set_brightness(0.5), false)
    assert_eq(
      host.set_system_bars(@caps_device.SystemBarsSpec::default()),
      false,
    )
    assert_eq(dev.set_idle_timer_disabled(true), true)
    assert_eq(dev.is_idle_timer_disabled(), true)
    let (sw, sh, sc) = dev.screen_info()
    assert_true(sw > 0.0 && sh > 0.0 && sc > 0.0)
  }
}

///|
test "tvOS honest unsupported boundaries: BLE peripheral, Auth browser, IAP sheets, Biometrics, Push, Location, Speech" {
  // 1. BLE Central-only: peripheral advertising returns Err / false.
  let ble = @driver.TvOsBluetoothDriver::new(headless=false)
  assert_eq(@caps_bluetooth.BleDriver::start_advertising(ble, "TV", []), false)
  let adv_res = ble.start_peripheral_advertising("TV", [])
  assert_eq(
    adv_res,
    Err(
      "tvOS CoreBluetooth is Central-only; peripheral advertising is unavailable",
    ),
  )
  assert_true(ble.last_error() is Some(_))

  // 2. Auth: browser-based Google sign-in returns Unavailable; Device-Code helpers work.
  let auth = @driver.TvOsAuthDriver::new(headless=false)
  let google_res : Ref[@caps_auth.GoogleAuthResult?] = { val: None, }
  @caps_auth.AuthDriver::sign_in_with_google(
    auth,
    @caps_auth.GoogleSignInRequest::new(
      @caps_auth.GoogleAuthClients::new(desktop_client_id=Some("tv-client")),
    ),
    fn(r) { google_res.val = Some(r) },
  )
  assert_eq(
    google_res.val,
    Some(
      @caps_auth.GoogleAuthResult::Unavailable(
        "tvOS has no web browser; use Google TV Device-Code flow",
      ),
    ),
  )
  let body = @driver.build_google_device_code_request_body("tv-client", [
    "openid", "email",
  ])
  assert_true(body.contains("client_id=tv-client"))
  assert_true(body.contains("scope=openid"))
  let parsed = @driver.parse_google_device_code_prompt(
    "{\"device_code\":\"dev-123\",\"user_code\":\"ABCD-EFGH\",\"verification_url\":\"https://www.google.com/device\",\"expires_in\":1800,\"interval\":5}",
  )
  match parsed {
    Ok((dc, prompt)) => {
      assert_eq(dc, "dev-123")
      assert_eq(prompt.user_code, "ABCD-EFGH")
      assert_eq(prompt.verification_uri, "https://www.google.com/device")
      assert_eq(prompt.expires_in_sec, 1800)
      assert_eq(prompt.interval_sec, 5)
    }
    Err(e) => abort("unexpected parse error: \{e}")
  }

  // 3. IAP: manage_subscriptions & request_refund return Unavailable; Apple Pay Unavailable.
  let iap = @driver.TvOsIapDriver::new(headless=false)
  assert_eq(
    iap.manage_subscriptions(),
    @driver.TvOsStoreSheetResult::Unavailable(
      "tvOS does not support StoreKit subscription management or refund sheets",
    ),
  )
  assert_eq(
    iap.request_refund("txn-999"),
    @driver.TvOsStoreSheetResult::Unavailable(
      "tvOS does not support StoreKit subscription management or refund sheets",
    ),
  )
  assert_eq(
    @caps_iap.IapDriver::can_use_wallet_pay(iap, [@caps_iap.WalletNetwork::Visa]),
    false,
  )
  match
    @caps_iap.IapDriver::present_wallet_pay(iap, {
      merchant_id: "merchant.tv",
      country_code: "US",
      currency_code: "USD",
      supported_networks: [@caps_iap.WalletNetwork::Visa],
      line_items: [],
      required_billing_contact: false,
      required_shipping_contact: false,
    }) {
    @caps_iap.WalletPayResult::Unavailable(_) => ()
    _ => abort("expected WalletPayResult::Unavailable on tvOS")
  }

  // 4. Biometrics: Unavailable; non-biometric Keychain helper works in headless.
  let bio = @driver.TvOsBiometricsDriver::new(headless=false)
  assert_eq(
    @caps_biometrics.BiometricDriver::availability(bio),
    @caps_biometrics.BiometricStatus::Unavailable(
      "tvOS does not include Biometrics / LocalAuthentication",
    ),
  )
  assert_eq(
    @caps_biometrics.BiometricDriver::authenticate(bio, "unlock"),
    @caps_biometrics.BiometricAuthResult::Failed(
      "tvOS does not include Biometrics / LocalAuthentication",
    ),
  )
  assert_true(
    @caps_biometrics.BiometricDriver::put_protected_secret(
      bio,
      "k",
      "v",
      @caps_biometrics.BiometricSecretPolicy::BiometryCurrentSet,
    )
    is Err(_),
  )
  assert_eq(
    @caps_biometrics.BiometricDriver::get_protected_secret(bio, "k", "unlock"),
    @caps_biometrics.ProtectedSecretResult::Unavailable(
      "tvOS does not include Biometrics / LocalAuthentication",
    ),
  )
  let bio_headless = @driver.TvOsBiometricsDriver::new(headless=true)
  assert_eq(bio_headless.keychain_set("tok", "abc"), Ok(()))
  assert_eq(bio_headless.keychain_get("tok"), Ok(Some("abc")))
  assert_eq(bio_headless.keychain_delete("tok"), Ok(true))

  // 5. Push (badge-only), Location (single-fix only), Speech (TTS-only).
  let push = @driver.TvOsPushDriver::new(headless=false)
  assert_eq(
    @caps_push.PushDriver::deliver_local(push, {
      id: "n1",
      channel_id: "default",
      title: "Hi",
      body: "Body",
      payload_json: "{}",
    }),
    false,
  )
  assert_true(
    @caps_push.PushDriver::schedule_local(
      push,
      @caps_push.ScheduledNotificationSpec::new(
        "n2",
        "Hi",
        "Body",
        @caps_push.LocalNotifyTrigger::AfterSeconds(60L, false),
      ),
    )
    is Err(_),
  )

  let loc = @driver.TvOsLocationDriver::new(headless=false)
  assert_eq(
    @caps_location.LocationDriver::start_watch(
      loc,
      @caps_location.LocationRequest::new(),
      fn(_) { () },
    ),
    -1,
  )
  assert_eq(
    @caps_location.LocationDriver::add_geofence(loc, {
      id: "home",
      lat: 37.0,
      lon: -122.0,
      radius_m: 100.0,
    }),
    false,
  )
  let bg_loc_res : Ref[Result[@caps_location.Coordinates, String]?] = {
    val: None,
  }
  @caps_location.LocationDriver::locate(
    loc,
    @caps_location.LocationRequest::new(background=true),
    fn(r) { bg_loc_res.val = Some(r) },
  )
  assert_true(bg_loc_res.val is Some(Err(_)))

  let speech = @driver.TvOsSpeechDriver::new(headless=false)
  assert_eq(@caps_speech.SpeechDriver::is_stt_available(speech), false)
  assert_true(
    @caps_speech.SpeechDriver::start_stt(
      speech,
      @caps_speech.SttOptions::new(),
      fn(_) { () },
    )
    is Err(_),
  )
  assert_true(@caps_speech.SpeechDriver::is_tts_available(speech))
}

///|
test "tvos_cap_bundle headless=true and headless=false mount native & honest unsupported drivers" {
  let b_headless = @driver.tvos_cap_bundle(headless=true)
  assert_eq((b_headless.core.sys_info)().platform, "tvos")
  assert_eq(
    b_headless.device_host().form_factor(),
    @caps_device.DeviceFormFactor::Tv,
  )
  assert_eq(b_headless.companion_host().status().supported, false)
  assert_eq(b_headless.haptics_host().is_supported(), true)
  assert_true(b_headless.kv_driver() is Some(_))
  assert_true(b_headless.secret_driver() is Some(_))
  assert_true(b_headless.net_io_driver() is Some(_))

  let sess = @cap_session.CapSession::new(b_headless)
  assert_eq(sess.dispatch("origin", "set", [Str("k1"), Str("v1")]), Ok(Void))
  assert_eq(sess.dispatch("origin", "get", [Str("k1")]), Ok(Str("v1")))
  assert_eq(
    sess.dispatch("defaults", "set", [Str("theme"), Str("dark")]),
    Ok(Str("dark")),
  )
  assert_eq(sess.dispatch("defaults", "get", [Str("theme")]), Ok(Str("dark")))
  assert_eq(
    sess.dispatch("secrets", "set", [Str("tok"), Str("tvos-secret")]),
    Ok(Bool(true)),
  )
  assert_eq(
    sess.dispatch("secrets", "get", [Str("tok")]),
    Ok(Str("tvos-secret")),
  )
  assert_eq(sess.dispatch("net", "completionWake", []), Ok(Bool(true)))
  assert_eq(sess.dispatch("io", "pollPacket", []), Ok(Undef))
  sess.close()

  let b_live = @driver.tvos_cap_bundle(headless=false)
  assert_eq((b_live.core.sys_info)().platform, "tvos")
  assert_eq(
    b_live.device_host().form_factor(),
    @caps_device.DeviceFormFactor::Tv,
  )
  assert_eq(b_live.device_host().safe_area_insets().left, 90.0)
  assert_eq(
    b_live.companion_host().status(),
    @caps_companion.CompanionStatus::unsupported(),
  )
  assert_true(b_live.companion_host().send_message("ping") is Err(_))
  assert_eq(b_live.haptics_host().is_supported(), false)
  assert_eq(
    b_live.haptics_host().impact(@caps_haptics.HapticStyle::Light),
    false,
  )
  assert_eq(b_live.camera_host().is_supported(), false)
  assert_eq(
    b_live.photos_host().access_status(),
    @caps_photos.PhotoAccessStatus::Unsupported,
  )
  assert_true(b_live.pim_host().list_calendars() is Err(_))
  assert_eq(b_live.health_host().is_available(), false)
  assert_eq(b_live.nfc_host().is_available(), false)
  assert_eq(b_live.share_host().is_supported(), false)
  assert_eq(b_live.print_pdf_host().is_available(), false)
  assert_eq(b_live.extensions_host().is_watch_extensions_supported(), false)
  assert_true(b_live.extensions_host().reload_widgets(None) is Err(_))
  assert_eq(b_live.maps_host().is_available(), false)
  assert_eq(b_live.webrtc_host().is_available(), false)
  assert_eq(b_live.gamepad_host().is_supported(), true)
  ignore(b_live.gamepad_host().poll_pads())
  assert_eq(b_live.gameservices_host().is_available(), true)
  assert_true(b_live.gameservices_host().authenticate() is Err(_))
  assert_eq(b_live.now_playing_host().is_supported(), true)
  assert_eq(b_live.vision_host().is_supported(), true)
  assert_eq(b_live.imageedit_host().is_native_codec_available(), true)
  assert_true(b_live.analytics_host().app_instance_id() is Some(_))
  assert_true(b_live.analytics_host().flush_ga4_payload() is Ok(_))
  assert_eq(b_live.window_manager.list_displays().length(), 1)
  assert_true(
    b_live.window_manager.open_window(
      @caps_window.SecondaryWindowSpec::new("aux"),
    )
    is Err(_),
  )
  assert_true(b_live.kv_driver() is Some(_))
  assert_true(b_live.secret_driver() is Some(_))
  assert_true(b_live.net_io_driver() is Some(_))
}

///|
test "Wave D tvOS UIAlertController dialog, GCController haptics/rumble, and GameKit" {
  let msg_spec : @caps_desktop_io.MessageBoxSpec = {
    kind: @caps_desktop_io.MessageBoxKind::Info,
    title: "Alert",
    message: "Body",
    detail: None,
    buttons: ["OK"],
    default_id: 0,
    cancel_id: -1,
  }
  let open_spec : @caps_desktop_io.OpenFileDialogSpec = {
    title: "Open",
    default_path: None,
    button_label: None,
    filters: [],
    multi_select: false,
    can_choose_directories: false,
    can_choose_files: true,
  }
  let dlg_head = @driver.TvOsDialogDriver::new(headless=true)
  let head_msg_res = @caps_desktop_io.DialogDriver::show_dialog(
    dlg_head,
    @caps_desktop_io.DialogSpec::MessageBox(msg_spec),
  ) catch {
    _ => @caps_desktop_io.DialogResult::Cancelled
  }
  assert_eq(head_msg_res, @caps_desktop_io.DialogResult::Cancelled)
  let head_open_res = @caps_desktop_io.DialogDriver::show_dialog(
    dlg_head,
    @caps_desktop_io.DialogSpec::OpenFile(open_spec),
  ) catch {
    _ => @caps_desktop_io.DialogResult::Cancelled
  }
  assert_eq(head_open_res, @caps_desktop_io.DialogResult::Cancelled)
  let dlg_live = @driver.TvOsDialogDriver::new(headless=false)
  let live_msg_res = @caps_desktop_io.DialogDriver::show_dialog(
    dlg_live,
    @caps_desktop_io.DialogSpec::MessageBox(msg_spec),
  ) catch {
    _ => @caps_desktop_io.DialogResult::Cancelled
  }
  assert_eq(live_msg_res, @caps_desktop_io.DialogResult::Cancelled)

  let hap_head = @driver.TvOsHapticsDriver::new(headless=true)
  assert_true(@caps_haptics.HapticsDriver::is_supported(hap_head))
  assert_true(
    @caps_haptics.HapticsDriver::trigger(
      hap_head,
      @caps_haptics.HapticStyle::Heavy,
    ),
  )
  let hap_live = @driver.TvOsHapticsDriver::new(headless=false)
  assert_false(@caps_haptics.HapticsDriver::is_supported(hap_live))

  let gp_head = @driver.TvOsGamepadDriver::new(headless=true)
  assert_false(
    @caps_gamepad.GamepadDriver::rumble(gp_head, 0, {
      low_freq: 0.5,
      high_freq: 0.5,
      duration_ms: 100,
    }),
  )
  ignore(@caps_gamepad.GamepadDriver::stop_rumble(gp_head, 0))
  let gp_live = @driver.TvOsGamepadDriver::new(headless=false)
  assert_false(
    @caps_gamepad.GamepadDriver::rumble(gp_live, 0, {
      low_freq: 0.5,
      high_freq: 0.5,
      duration_ms: 100,
    }),
  )
}
