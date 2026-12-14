///|
test "watchos_cap_bundle headless=true uses memory mode with Watch form factor" {
  let bundle = @driver.watchos_cap_bundle(headless=true)
  assert_eq((bundle.core.sys_info)().platform, "watchos")
  assert_eq(bundle.device.form_factor(), @caps_device.DeviceFormFactor::Watch)
  assert_true(bundle.extensions.is_watch_extensions_supported())
}

///|
test "watchos_cap_bundle headless=false enforces honest watchOS native boundaries" {
  let bundle = @driver.watchos_cap_bundle(headless=false)
  assert_eq((bundle.core.sys_info)().platform, "watchos")
  assert_eq(bundle.device.form_factor(), @caps_device.DeviceFormFactor::Watch)

  // Extensions: watchOS complications supported, Wear OS tile -> honest false & Err
  assert_true(bundle.extensions.is_watch_extensions_supported())
  assert_true(bundle.extensions.is_watch_complications_supported())
  assert_false(bundle.extensions.is_wear_tiles_supported())
  let wear_res = bundle.extensions.set_wear_tile(
    @caps_extensions.WearTileSpec::new("tile_1", "Steps", "4200"),
  )
  assert_eq(wear_res, Err("Wear OS tiles unsupported on watchOS"))

  // Companion: honest unsupported on host without WCSession
  if !@driver.is_watch_connectivity_available() {
    assert_eq(
      bundle.companion.status(),
      @caps_companion.CompanionStatus::unsupported(),
    )
    assert_true(bundle.companion.send_message("ping", false) is Err(_))
    assert_true(
      bundle.companion.set_application_context("{\"k\":\"v\"}") is Err(_),
    )
  }

  // Speech: STT unavailable on watchOS
  assert_false(bundle.speech.is_stt_available())
  let stt_res = bundle.speech.start_stt(@caps_speech.SttOptions::new(), fn(_t) {
    ()
  })
  match stt_res {
    Err(msg) => assert_true(msg.contains("SFSpeechRecognizer"))
    Ok(_) => abort("expected watchOS STT to return Err")
  }

  // Compliance: ATT is NotApplicable on watchOS
  assert_eq(
    bundle.compliance.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    bundle.compliance.request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )

  // Biometrics unavailable on watchOS
  match bundle.biometrics.availability() {
    @caps_biometrics.BiometricStatus::Unavailable(_) => ()
    _ => abort("expected Unavailable biometrics on watchOS")
  }

  // Bluetooth Central-only: advertising returns false
  assert_false(bundle.bluetooth.start_advertising("watch", []))

  // WatchOS-absent caps honestly report unsupported
  assert_false(bundle.camera.is_supported())
  assert_false(bundle.nfc.is_available())
  assert_false(bundle.gamepad.is_supported())
  assert_false(bundle.gameservices.is_available())
  assert_false(bundle.webrtc.is_available())
  assert_false(bundle.maps.is_available())
  assert_false(bundle.print_pdf.is_available())
  assert_false(bundle.pty.is_supported())
  assert_false(bundle.share.is_supported())
  assert_false(bundle.vision.is_supported())
  assert_false(bundle.process.is_supported())
  assert_false(bundle.clipboard.has_text())
  assert_eq(
    bundle.photos.access_status(),
    @caps_photos.PhotoAccessStatus::Unsupported,
  )
  assert_false(bundle.discovery.is_supported())
  assert_true(bundle.pim.list_calendars() is Err(_))
}

///|
test "WatchOsExtensionsDriver persists all 5 WidgetKit complication families" {
  let ext = @driver.WatchOsExtensionsDriver::new(
    storage_root_override=Some("/tmp/caps-watchos-complications-test"),
  )
  assert_true(
    @caps_extensions.ExtensionsDriver::is_watch_extensions_supported(ext),
  )
  let entries : Array[@caps_extensions.WatchComplicationEntry] = [
    @caps_extensions.WatchComplicationEntry::new(
      "c_corner",
      @caps_extensions.WatchComplicationFamily::Corner,
      "HR",
      "72 bpm",
    ),
    @caps_extensions.WatchComplicationEntry::new(
      "c_circular",
      @caps_extensions.WatchComplicationFamily::Circular,
      "Ring",
      "80%",
      progress=Some(0.8),
    ),
    @caps_extensions.WatchComplicationEntry::new(
      "c_rect",
      @caps_extensions.WatchComplicationFamily::Rectangular,
      "Workout",
      "5.2 km",
    ),
    @caps_extensions.WatchComplicationEntry::new(
      "c_inline",
      @caps_extensions.WatchComplicationFamily::Inline,
      "Next",
      "Standup 10:00",
    ),
    @caps_extensions.WatchComplicationEntry::new(
      "c_xl",
      @caps_extensions.WatchComplicationFamily::ExtraLarge,
      "Steps",
      "8,412",
    ),
  ]
  assert_eq(
    @caps_extensions.ExtensionsDriver::set_watch_complications(ext, entries),
    Ok(()),
  )
  assert_eq(ext.complications().length(), 5)
  assert_eq(ext.reload_count(), 1)
  assert_eq(
    @caps_extensions.ExtensionsDriver::set_wear_tile(
      ext,
      @caps_extensions.WearTileSpec::new("t", "Title", "Body"),
    ),
    Err("Wear OS tiles unsupported on watchOS"),
  )
  assert_eq(
    @caps_extensions.ExtensionsDriver::clear_watch_complications(ext),
    Ok(()),
  )
  assert_eq(ext.complications().length(), 0)
  assert_eq(ext.reload_count(), 2)
}

///|
test "WatchOsAnalyticsDriver persists consent and formats GA4 Measurement Protocol" {
  let analytics = @driver.WatchOsAnalyticsDriver::new(
    defaults_prefix="caps.analytics.watchos.unit_test.",
  )
  assert_true(
    @caps_analytics.AnalyticsDriver::app_instance_id(analytics) is Some(_),
  )
  assert_true(@caps_analytics.AnalyticsDriver::set_enabled(analytics, true))
  assert_true(
    @caps_analytics.AnalyticsDriver::set_consent(
      analytics,
      @caps_analytics.AnalyticsConsent::all_denied(),
    ),
  )
  assert_eq(
    @caps_analytics.AnalyticsDriver::consent(analytics),
    @caps_analytics.AnalyticsConsent::all_denied(),
  )
  assert_eq(
    @caps_analytics.AnalyticsDriver::log_event(
      analytics,
      @caps_analytics.AnalyticsEvent::new("suppressed_evt"),
    ),
    Ok(()),
  )
  let suppressed_json = @caps_analytics.AnalyticsDriver::flush_ga4_payload(
    analytics,
  )
  match suppressed_json {
    Ok(s) => assert_false(s.contains("suppressed_evt"))
    Err(e) => abort("unexpected flush error: \{e}")
  }

  assert_true(
    @caps_analytics.AnalyticsDriver::set_consent(
      analytics,
      @caps_analytics.AnalyticsConsent::all_granted(),
    ),
  )
  assert_eq(
    @caps_analytics.AnalyticsDriver::log_event(
      analytics,
      @caps_analytics.AnalyticsEvent::new("watch_workout_started"),
    ),
    Ok(()),
  )
  match @caps_analytics.AnalyticsDriver::flush_ga4_payload(analytics) {
    Ok(payload) => assert_true(payload.contains("watch_workout_started"))
    Err(e) => abort("unexpected flush error: \{e}")
  }
}

///|
test "WatchOsDeviceDriver AOD ambient, rotary crown, Crypto, and SQLite3" {
  let dev = @driver.WatchOsDeviceDriver::new()
  assert_eq(
    @caps_device.DeviceDriver::form_factor(dev),
    @caps_device.DeviceFormFactor::Watch,
  )
  let crown_deltas : Array[Double] = []
  let crown_id = @caps_device.DeviceDriver::on_rotary_crown(dev, fn(ev) {
    crown_deltas.push(ev.delta)
  })
  dev.emit_rotary_crown(@caps_device.RotaryCrownEvent::new(1.5))
  assert_eq(crown_deltas, [1.5])
  @caps_device.DeviceDriver::off_rotary_crown(dev, crown_id)
  dev.emit_rotary_crown(@caps_device.RotaryCrownEvent::new(2.0))
  assert_eq(crown_deltas, [1.5])

  let ambient_hits : Array[Bool] = []
  let amb_id = @caps_device.DeviceDriver::on_ambient_change(dev, fn(st) {
    ambient_hits.push(st.active)
  })
  dev.set_ambient_state(
    @caps_device.AmbientDisplayState::new(active=true, burn_in_protection=true),
  )
  assert_true(@caps_device.DeviceDriver::ambient_state(dev).active)
  assert_eq(ambient_hits, [true])
  @caps_device.DeviceDriver::off_ambient_change(dev, amb_id)

  let crypto = @driver.WatchOsCryptoDriver::new()
  let rnd = @caps_crypto.CryptoDriver::fill_random(crypto, 16) catch {
    e => abort("crypto fill_random failed: \{e}")
  }
  assert_eq(rnd.length(), 16)

  let sqlite = @driver.WatchOsSqliteDriver::new()
  let conn = @caps_db.SqliteDriver::open(
    sqlite,
    ":memory:",
    options=@caps_db.OpenOptions::default(),
  ) catch {
    e => abort("sqlite open failed: \{e}")
  }
  defer conn.close()
  conn.exec("CREATE TABLE metrics (k TEXT, v INT);") catch {
    e => abort("sqlite create failed: \{e}")
  }
  conn.exec("INSERT INTO metrics VALUES ('hr', 72);") catch {
    e => abort("sqlite insert failed: \{e}")
  }
  let stmt = conn.prepare("SELECT v FROM metrics WHERE k = 'hr';") catch {
    e => abort("sqlite prepare failed: \{e}")
  }
  defer stmt.finalize()
  let rows = stmt.rows() catch { e => abort("sqlite rows failed: \{e}") }
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].get_int64(0), Some(72L))
}

///|
test "Wave D watchOS WatchOsAudioOutputDriver, shared HealthKit, and CoreMotion sensors" {
  let audio = @driver.WatchOsAudioOutputDriver::new()
  assert_eq(
    @caps_audio.AudioOutputDriver::backend_name(audio),
    "watchos-avaudioengine",
  )
  assert_false(@caps_audio.AudioOutputDriver::is_supported(audio))
  let opened : Result[
    &@caps_audio.AudioOutputStreamHandle,
    @caps_audio.AudioError,
  ] = Ok(@caps_audio.AudioOutputDriver::open_stream(audio, 48000.0, 2, 256)) catch {
    e => Err(e)
  }
  assert_true(opened is Err(_))

  let health = @driver.WatchOsHealthDriver::new()
  assert_true(
    @caps_health.HealthDriver::write_sample(
      health,
      @caps_health.HealthSample::new(Steps, 1200.0, 100L, 200L, unit="count"),
    )
    is Err(_),
  )

  let b_live = @driver.watchos_cap_bundle(
    headless=false,
    app_id="com.example.watch",
  )
  assert_eq(
    @caps_audio.AudioOutputDriver::backend_name(b_live.audio),
    "watchos-avaudioengine",
  )
  assert_true(b_live.kv_driver() is Some(_))
  assert_true(b_live.secret_driver() is Some(_))
  assert_true(b_live.net_io_driver() is Some(_))
}
