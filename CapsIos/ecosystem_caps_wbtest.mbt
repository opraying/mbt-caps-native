///|
test "Ios ecosystem drivers work safely on host in headless mode" {
  let loc = @caps_location.LocationHost::new(ios_location_driver(headless=true))
  assert_true(loc.is_supported())

  let auth = @caps_auth.AuthHost::new(IosAuthDriver::new(headless=true))
  assert_true(auth.is_supported())

  let ble = @caps_bluetooth.BleHost::new(ios_ble_driver(headless=true))
  assert_true(ble.is_powered_on())

  let nfc = @caps_nfc.NfcHost::new(IosNfcDriver::new(headless=true))
  assert_true(nfc.is_available())

  let power = @caps_power.PowerHost::new(IosPowerDriver::new(headless=true))
  assert_true(power.set_keep_awake(@caps_power.WakeLockKind::Display, true))
  assert_true(power.is_keep_awake(@caps_power.WakeLockKind::Display))

  let bg = @caps_background.BackgroundHost::new(
    IosBackgroundDriver::new(headless=true),
  )
  assert_true(bg.is_supported())
  let tok = match bg.begin_short_task("ios-headless-sync") {
    Ok(t) => t
    Err(msg) => fail(msg)
  }
  assert_true(bg.end_short_task(tok))

  let speech = @caps_speech.SpeechHost::new(ios_speech_driver(headless=true))
  assert_true(speech.is_stt_available())
  assert_true(speech.is_tts_available())
  assert_eq(speech.speak(@caps_speech.TtsSpeakSpec::new("Hello iOS")), Ok(()))
  speech.stop_speaking()

  let np = @caps_now_playing.NowPlayingHost::new(
    ios_now_playing_driver(headless=true),
  )
  assert_true(np.is_supported())
  assert_true(
    np.set_info(
      @caps_now_playing.NowPlayingInfo::new("iOS Track", is_playing=true),
    ),
  )
  np.clear()

  let vision = @caps_vision.VisionHost::new(ios_vision_driver(headless=true))
  assert_true(vision.is_supported())

  let gamepad = @caps_gamepad.GamepadHost::new(
    ios_gamepad_driver(headless=true),
  )
  assert_true(gamepad.is_supported())

  let cloud = @caps_cloud_sync.CloudSyncHost::new(
    ios_cloud_sync_driver(headless=true),
  )
  assert_true(cloud.is_cloud_available())
  assert_true(cloud.kv_set("k", "v"))
  assert_eq(cloud.kv_get("k"), Some("v"))
}

///|
test "Wave A iOS honest-feedback guards (unsigned auth, passkeys, health)" {
  let auth = @caps_auth.AuthHost::new(IosAuthDriver::new(headless=false))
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
    IosHealthDriver::new(headless=false),
  )
  assert_false(health.is_available())
  assert_true(
    health.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L)
    is Err(_),
  )
}
