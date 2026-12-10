///|
test "Linux ecosystem mappers (Portal Inhibit flags, Gio NetworkConnectivity)" {
  assert_eq(linux_inhibit_flags(false, false), 0U)
  assert_eq(linux_inhibit_flags(true, false), @Portal.inhibit_idle)
  assert_eq(linux_inhibit_flags(false, true), @Portal.inhibit_suspend)
  assert_eq(
    linux_inhibit_flags(true, true),
    @Portal.inhibit_idle | @Portal.inhibit_suspend,
  )

  let full_net = gio_connectivity_to_network_status(
    true,
    false,
    @Gio.NetworkConnectivity::Full,
  )
  assert_true(full_net.online)
  assert_eq(full_net.kind, @caps_power.NetworkKind::Ethernet)
  assert_false(full_net.metered)

  let local_net = gio_connectivity_to_network_status(
    true,
    true,
    @Gio.NetworkConnectivity::Local,
  )
  assert_false(local_net.online)
  assert_eq(local_net.kind, @caps_power.NetworkKind::Offline)
}

///|
test "Linux ecosystem drivers operate cleanly in headless mode" {
  // Power wake-locks -> Portal Inhibit bitmask
  let pdrv = LinuxPowerDriver::new(headless=true)
  let phost = @caps_power.PowerHost::new(pdrv)
  assert_true(phost.set_keep_awake(@caps_power.WakeLockKind::Display, true))
  assert_eq(pdrv.last_inhibit_flags(), @Portal.inhibit_idle)
  assert_true(phost.set_keep_awake(@caps_power.WakeLockKind::System, true))
  assert_eq(
    pdrv.last_inhibit_flags(),
    @Portal.inhibit_idle | @Portal.inhibit_suspend,
  )

  // Location geofence auto-trigger
  let ldrv = LinuxLocationDriver::new(headless=true)
  let lhost = @caps_location.LocationHost::new(ldrv)
  let mut fence_entered = false
  lhost.on_geofence(fn(ev) {
    if ev == @caps_location.GeofenceEvent::Entered("lab") {
      fence_entered = true
    }
  })
  assert_true(
    lhost.add_geofence({ id: "lab", lat: 37.0, lon: -122.0, radius_m: 200.0, }),
  )
  ldrv.push_location(@caps_location.Coordinates::new(37.0, -122.0))
  assert_true(fence_entered)

  // Speech default eSpeak NG voice
  let sdrv = LinuxSpeechDriver::new(headless=true)
  let shost = @caps_speech.SpeechHost::new(sdrv)
  assert_true(shost.voices().length() >= 1)

  // Background task lifecycle
  let bdrv = LinuxBackgroundDriver::new(headless=true)
  let bhost = @caps_background.BackgroundHost::new(bdrv)
  match bhost.begin_short_task("linux-index") {
    Ok(id) => assert_true(bhost.end_short_task(id))
    Err(e) => fail("unexpected error: \{e}")
  }

  // CloudSync KVS + docs
  let cdrv = LinuxCloudSyncDriver::new(headless=true)
  let chost = @caps_cloud_sync.CloudSyncHost::new(cdrv)
  assert_true(chost.kv_set("lin_k", "lin_v"))
  assert_eq(chost.kv_get("lin_k"), Some("lin_v"))

  // Auth, BLE, NFC, NowPlaying, Vision, Gamepad instantiate and dispatch cleanly
  let adrv = LinuxAuthDriver::new(headless=true)
  let ble = LinuxBleDriver::new(headless=true)
  let nfc = LinuxNfcDriver::new(headless=true)
  let np = LinuxNowPlayingDriver::new(headless=true)
  let vis = LinuxVisionDriver::new(headless=true)
  let gp = LinuxGamepadDriver::new(headless=true)
  assert_false(@caps_auth.AuthHost::new(adrv).is_supported())
  assert_false(@caps_bluetooth.BleHost::new(ble).is_powered_on())
  assert_false(@caps_nfc.NfcHost::new(nfc).is_available())
  assert_true(
    @caps_now_playing.NowPlayingHost::new(np).set_info(
      @caps_now_playing.NowPlayingInfo::new("Song"),
    ),
  )
  assert_true(
    @caps_vision.VisionHost::new(vis).analyze_image(b"\x89PNG") is Ok(_),
  )
  assert_eq(@caps_gamepad.GamepadHost::new(gp).poll_pads().length(), 0)
}

///|
test "Wave A Linux honest-feedback guards (health, eyedropper)" {
  let health = @caps_health.HealthHost::new(
    LinuxHealthDriver::new(headless=false),
  )
  assert_false(health.is_available())
  assert_true(
    health.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L)
    is Err(_),
  )

  let eye = @caps_desktop_io.EyedropperHost::new(
    LinuxEyedropperProvider::new(headless=false),
  )
  assert_false(eye.is_supported())
  assert_true(
    eye.pick_color() is @caps_desktop_io.EyedropperResult::Unavailable(_),
  )
}
