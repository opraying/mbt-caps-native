///|
test "macos_cap_bundle wires IAP, Push, and all 11 ecosystem drivers in headless mode" {
  let caps = MacosCapBridge::new()
  let bundle = macos_cap_bundle(caps, headless=true)
  assert_true(bundle.iap_host().is_available())
  assert_true(bundle.push_host().is_supported())
  assert_true(bundle.location_host().is_supported())
  assert_true(bundle.auth_host().is_supported())
  assert_true(bundle.ble_host().is_powered_on())
  assert_true(bundle.nfc_host().is_available())
  assert_true(bundle.power_host().is_online())
  assert_true(bundle.background_host().is_supported())
  assert_true(bundle.speech_host().is_stt_available())
  assert_true(bundle.speech_host().is_tts_available())
  assert_true(bundle.now_playing_host().is_supported())
  assert_true(bundle.vision_host().is_supported())
  assert_true(bundle.gamepad_host().is_supported())
  assert_true(bundle.cloud_sync_host().is_cloud_available())

  let power = bundle.power_host()
  assert_true(power.set_keep_awake(@caps_power.WakeLockKind::Display, true))
  assert_true(power.is_keep_awake(@caps_power.WakeLockKind::Display))

  let bg = bundle.background_host()
  let tok = match bg.begin_short_task("macos-headless-flush") {
    Ok(t) => t
    Err(msg) => fail(msg)
  }
  assert_true(bg.end_short_task(tok))

  let np = bundle.now_playing_host()
  assert_true(
    np.set_info(
      @caps_now_playing.NowPlayingInfo::new("Track 1", is_playing=true),
    ),
  )
  np.clear()

  let cloud = bundle.cloud_sync_host()
  assert_true(cloud.kv_set("theme", "dark"))
  assert_eq(cloud.kv_get("theme"), Some("dark"))
}

///|
test "Wave A macOS honest-feedback guards (unsigned auth, passkeys, health, webrtc)" {
  let auth = @caps_auth.AuthHost::new(MacosAuthDriver::new(headless=false))
  let mut apple_err = false
  auth.sign_in_with_apple({ scopes: [], nonce: None, }, fn(res) {
    if res is Err(_) {
      apple_err = true
    }
  })
  assert_true(apple_err)

  let challenge : @caps_auth.PasskeyChallenge = {
    rp_id: "example.com",
    challenge_b64url: "dGVzdA",
    user_id: Some("u1"),
    user_name: Some("alice"),
  }
  let mut create_err = false
  auth.create_passkey(challenge, fn(res) {
    if res is Err(_) {
      create_err = true
    }
  })
  assert_true(create_err)
  let mut auth_err = false
  auth.authenticate_passkey(challenge, fn(res) {
    if res is Err(_) {
      auth_err = true
    }
  })
  assert_true(auth_err)

  let health = @caps_health.HealthHost::new(
    MacosHealthDriver::new(headless=false),
  )
  assert_false(health.is_available())
  assert_true(
    health.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L)
    is Err(_),
  )

  let rtc = @caps_webrtc.WebRtcHost::new(macos_web_rtc_driver(headless=false))
  assert_false(rtc.is_available())
  assert_true(rtc.create_peer(@caps_webrtc.RtcPeerSpec::new("p1")) is Err(_))
}

///|
test "MAC-P1-3/P1-4: SK class name image_id isolation, biometrics callback/re-entrancy, eyedropper guards" {
  let img_tag = "\{@Objc2Runtime.image_id()}"
  let n1 = macos_next_sk_class_name("CapsMacosSKObserver")
  let n2 = macos_next_sk_class_name("CapsMacosSKObserver")
  assert_true(n1.contains(img_tag))
  assert_true(n2.contains(img_tag))
  assert_true(n1 != n2)
  let ext_n = macos_next_store_ext_class_name("CapsMacosMXSubscriber")
  assert_true(ext_n.contains(img_tag))

  // Biometrics headless callback succeeds immediately
  let bio_head = MacosBiometricsDriver::new(headless=true)
  let cb_res : Ref[@caps_biometrics.BiometricAuthResult?] = { val: None, }
  bio_head.authenticate_with_callback("unlock", fn(r) { cb_res.val = Some(r) })
  assert_eq(
    cb_res.val,
    Some(@caps_biometrics.BiometricAuthResult::Authenticated),
  )

  // Biometrics re-entrancy guard rejects concurrent live requests immediately
  let bio_live = MacosBiometricsDriver::new(headless=false)
  let prev_in_flight = macos_biometrics_in_flight.val
  macos_biometrics_in_flight.val = true
  defer {
    macos_biometrics_in_flight.val = prev_in_flight
  }
  let re_cb : Ref[@caps_biometrics.BiometricAuthResult?] = { val: None, }
  bio_live.authenticate_with_callback("reenter", fn(r) { re_cb.val = Some(r) })
  assert_eq(
    re_cb.val,
    Some(
      @caps_biometrics.BiometricAuthResult::Failed(
        "biometric authentication already in progress",
      ),
    ),
  )
  assert_eq(
    @caps_biometrics.BiometricDriver::authenticate(bio_live, "reenter"),
    @caps_biometrics.BiometricAuthResult::Failed(
      "biometric authentication already in progress",
    ),
  )

  // Eyedropper headless & cancel guards return honest Unavailable without 10ms premature cancel
  let eye_head = MacosEyedropperProvider::new(headless=true)
  assert_false(eye_head.is_supported())
  let eye_cb : Ref[@caps_desktop_io.EyedropperResult?] = { val: None, }
  eye_head.pick_color_async(fn(r) { eye_cb.val = Some(r) })
  assert_true(
    match eye_cb.val {
      Some(@caps_desktop_io.EyedropperResult::Unavailable(_)) => true
      _ => false
    },
  )
  eye_head.cancel()
  assert_false(eye_head.is_sampling())

  if macos_ns_app_is_nil() {
    let eye_live = MacosEyedropperProvider::new(headless=false)
    assert_true(
      match @caps_desktop_io.EyedropperProvider::pick_color(eye_live) {
        @caps_desktop_io.EyedropperResult::Unavailable(_) => true
        _ => false
      },
    )
  }
}

///|
test "CapsMacos fs_read_at and per-session DialogBackedFilePanel isolation" {
  let tmp = "scratchpad/macos_read_at_test.bin"
  assert_true(fs_write_all(tmp, b"0123456789abcdef") is Ok(_))
  defer ignore(fs_remove(tmp, false))
  assert_eq(fs_read_at(tmp, 4L, 5), Ok((b"45678", 16L)))
  assert_eq(fs_read_at(tmp, 14L, 8), Ok((b"ef", 16L)))
  assert_eq(fs_read_at(tmp, 20L, 4), Ok((b"", 16L)))
  assert_eq(fs_read_at(tmp, 0L, 0), Ok((b"", 16L)))
  assert_true(fs_read_at(tmp, -1L, 4) is Err(_))

  let caps = MacosCapBridge::new(headless=true)
  let bundle = macos_cap_bundle(caps, headless=true)
  assert_true(bundle.file_panel_driver() is None)
  assert_true(bundle.file_panel_factory is Some(_))
  let wakes_a = Ref(0)
  let wakes_b = Ref(0)
  let sess_a = @cap_session.CapSession::new(
    bundle,
    scope=@cap_session.SessionScope::new(wake=fn() { wakes_a.val += 1 }),
  )
  let sess_b = @cap_session.CapSession::new(
    bundle,
    scope=@cap_session.SessionScope::new(wake=fn() { wakes_b.val += 1 }),
  )
  assert_eq(
    sess_a.dispatch("files", "open", [Str("{}")]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 0))
  assert_eq(
    sess_b.dispatch("files", "open", [Str("{}")]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 1))
  sess_a.close()
  sess_b.close()
}
