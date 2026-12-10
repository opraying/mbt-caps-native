///|
/// Wave D whitebox unit tests for all 8 shared `apple-common` S2 drivers
/// (`AppleHealthDriver`, `AppleGameServicesDriver`, `AppleBleDriver`,
/// `AppleSpeechDriver`, `AppleCloudSyncDriver`, `AppleDiscoveryDriver`,
/// `ApplePimDriver`, `AppleMotionSensorDriver`).

///|
test "Wave D AppleHealthDriver headless round-trip and unbundled honesty" {
  let h_drv = AppleHealthDriver::new(headless=true)
  let h_host = @caps_health.HealthHost::new(h_drv)
  assert_true(h_host.is_available())
  assert_true(h_host.request_permissions([Steps], Read) is Ok(_))
  let s = @caps_health.HealthSample::new(
    Steps,
    4200.0,
    1000L,
    2000L,
    unit="count",
  )
  assert_true(h_host.write_sample(s) is Ok(_))
  match h_host.query_samples(Steps, 0L, 5000L) {
    Ok(rows) => assert_eq(rows.length(), 1)
    Err(e) => fail("health query_samples failed: \{e}")
  }

  // Non-headless on unsigned CLI runner must never crash or fake HealthKit writes
  let live = AppleHealthDriver::new(headless=false)
  let live_host = @caps_health.HealthHost::new(live)
  assert_true(live_host.write_sample(s) is Err(_))
}

///|
test "Wave D AppleGameServicesDriver headless lifecycle and unbundled honesty" {
  let g_drv = AppleGameServicesDriver::new(headless=true)
  let g_host = @caps_gameservices.GameServicesHost::new(g_drv)
  assert_true(g_host.is_available())
  assert_true(g_host.authenticate() is Ok(_))
  assert_true(g_host.report_achievement("ach_1", 100.0) is Ok(_))
  assert_eq(g_host.submit_score("lb_main", 999L), Ok(()))
  match
    g_host.load_scores(
      "lb_main",
      scope=@caps_gameservices.LeaderboardScope::Global,
      max=10,
    ) {
    Ok(entries) => assert_true(entries.length() >= 1)
    Err(e) => fail("load_scores failed: \{e}")
  }

  let live = AppleGameServicesDriver::new(headless=false)
  let live_host = @caps_gameservices.GameServicesHost::new(live)
  assert_true(live_host.authenticate() is Err(_))
}

///|
test "Wave D AppleBleDriver, AppleSpeechDriver, AppleCloudSyncDriver headless and live safety" {
  // BLE headless round-trip
  let ble = AppleBleDriver::new(headless=true)
  let ble_host = @caps_bluetooth.BleHost::new(ble)
  assert_true(ble_host.is_powered_on())
  assert_true(ble_host.start_scan(["180D"], fn(_p) { () }))
  ble_host.stop_scan()

  // Speech headless round-trip + live unbundled STT error
  let sp = AppleSpeechDriver::new(headless=true)
  let sp_host = @caps_speech.SpeechHost::new(sp)
  assert_true(sp_host.is_stt_available())
  assert_true(sp_host.is_tts_available())
  assert_eq(sp_host.speak(@caps_speech.TtsSpeakSpec::new("hello")), Ok(()))
  let live_sp = AppleSpeechDriver::new(headless=false)
  let live_sp_host = @caps_speech.SpeechHost::new(live_sp)
  assert_true(
    live_sp_host.start_stt(@caps_speech.SttOptions::new(), fn(_t) { () })
    is Err(_),
  )

  // CloudSync headless KV + document CRUD + live safety
  let cs = AppleCloudSyncDriver::new(headless=true)
  let cs_host = @caps_cloud_sync.CloudSyncHost::new(cs)
  assert_true(cs_host.is_cloud_available())
  assert_true(cs_host.kv_set("theme", "dark"))
  assert_eq(cs_host.kv_get("theme"), Some("dark"))
  assert_eq(cs_host.write_doc("note.txt", b"hi"), Ok(()))
  assert_eq(cs_host.read_doc("note.txt"), Ok(b"hi"))
  let live_cs = AppleCloudSyncDriver::new(headless=false)
  let live_cs_host = @caps_cloud_sync.CloudSyncHost::new(live_cs)
  if !live_cs_host.is_cloud_available() {
    assert_true(live_cs_host.write_doc("note.txt", b"hi") is Err(_))
  }
}

///|
test "Wave D AppleDiscoveryDriver, ApplePimDriver, AppleMotionSensorDriver headless and unbundled safety" {
  // Discovery headless
  let disc = AppleDiscoveryDriver::new(headless=true)
  let disc_host = @caps_discovery.DiscoveryHost::new(disc)
  let rec = @caps_discovery.ServiceRecord::new("Studio", "_app._tcp", 8080)
  let pub_id = match disc_host.publish(rec) {
    Ok(id) => id
    Err(e) => fail("discovery publish failed: \{e}")
  }
  assert_true(disc_host.unpublish(pub_id))

  // PIM headless returns "headless" auth and full CRUD; live unbundled fails honestly without TCC crash
  let pim = ApplePimDriver::new(headless=true)
  assert_eq(pim.calendar_authorization(), "headless")
  assert_eq(pim.reminders_authorization(), "headless")
  assert_eq(pim.contacts_authorization(), "headless")
  let pim_host = @caps_pim.PimHost::new(pim)
  let ev = @caps_pim.CalendarEvent::new("Sync", 100L, 200L)
  assert_true(pim_host.upsert_event(ev) is Ok(_))
  let live_pim = ApplePimDriver::new(headless=false)
  let live_pim_host = @caps_pim.PimHost::new(live_pim)
  assert_true(live_pim_host.list_calendars() is Err(_))
  assert_true(live_pim_host.search_contacts("") is Err(_))

  // Motion sensors headless + live unbundled safety
  let sens = AppleMotionSensorDriver::new(headless=true)
  let sens_host = @caps_sensors.SensorHost::new(sens)
  assert_true(
    sens_host.availability(@caps_sensors.SensorKind::Accelerometer).supported,
  )
  let live_sens = AppleMotionSensorDriver::new(headless=false)
  let live_sens_host = @caps_sensors.SensorHost::new(live_sens)
  let mut sens_err = false
  live_sens_host.start(@caps_sensors.SensorKind::Accelerometer) catch {
    _ => sens_err = true
  }
  assert_true(sens_err)
}
