///|
test "Windows ecosystem desktop helpers (WDA_EXCLUDEFROMCAPTURE, WS_EX_TRANSPARENT, concealed clipboard)" {
  assert_eq(windows_display_affinity_flags(true), WDA_EXCLUDEFROMCAPTURE)
  assert_eq(windows_display_affinity_flags(false), WDA_NONE)
  assert_eq(WDA_EXCLUDEFROMCAPTURE, 0x11U)

  let styled = windows_click_through_ex_style(0x00000080U, true)
  assert_eq(styled, 0x00000080U | WS_EX_TRANSPARENT)
  assert_eq(windows_click_through_ex_style(styled, false), 0x00000080U)

  assert_false(set_content_protection(0UL, true))
  ignore(set_content_protection(0x1234UL, true))
  assert_eq(content_protection_affinity(0x1234UL), Some(WDA_EXCLUDEFROMCAPTURE))
  ignore(set_content_protection(0x1234UL, false))
  assert_eq(content_protection_affinity(0x1234UL), Some(WDA_NONE))

  assert_false(set_click_through(0UL, true))
  ignore(set_click_through(0x5678UL, true))
  assert_true(is_click_through_enabled(0x5678UL))
  ignore(set_click_through(0x5678UL, false))
  assert_false(is_click_through_enabled(0x5678UL))

  assert_true(write_concealed_text("otp-998877", headless=true))
  assert_eq(last_concealed_clipboard_text(), Some("otp-998877"))
}

///|
test "WindowsPowerDriver computes SetThreadExecutionState bitmasks and tracks wake locks" {
  let drv = WindowsPowerDriver::new(headless=true)
  let host = @caps_power.PowerHost::new(drv)
  assert_eq(drv.last_execution_state(), WIN32_ES_CONTINUOUS)

  assert_true(host.set_keep_awake(@caps_power.WakeLockKind::Display, true))
  assert_eq(
    drv.last_execution_state(),
    WIN32_ES_CONTINUOUS | WIN32_ES_DISPLAY_REQUIRED,
  )
  assert_true(host.set_keep_awake(@caps_power.WakeLockKind::System, true))
  assert_eq(
    drv.last_execution_state(),
    WIN32_ES_CONTINUOUS | WIN32_ES_DISPLAY_REQUIRED | WIN32_ES_SYSTEM_REQUIRED,
  )
  assert_true(host.set_keep_awake(@caps_power.WakeLockKind::Display, false))
  assert_eq(
    drv.last_execution_state(),
    WIN32_ES_CONTINUOUS | WIN32_ES_SYSTEM_REQUIRED,
  )
  assert_true(host.set_keep_awake(@caps_power.WakeLockKind::System, false))
  assert_eq(drv.last_execution_state(), WIN32_ES_CONTINUOUS)
}

///|
test "windows_cap_bundle wires all 11 ecosystem drivers cleanly in headless mode" {
  let caps = Win32CapBridge::new(headless=true)
  let bundle = windows_cap_bundle(caps, headless=true)

  // Power
  assert_true(bundle.power_host().is_online())

  // Speech default Windows SAPI voices
  assert_true(bundle.speech_host().voices().length() >= 2)

  // Background short task lifecycle
  match bundle.background_host().begin_short_task("win-sync") {
    Ok(id) => assert_true(bundle.background_host().end_short_task(id))
    Err(e) => fail("unexpected error: \{e}")
  }

  // Cloud sync KVS + docs
  assert_true(bundle.cloud_sync_host().kv_set("win_k", "win_v"))
  assert_eq(bundle.cloud_sync_host().kv_get("win_k"), Some("win_v"))

  // Vision & Gamepad & NowPlaying & Location & Auth & BLE & NFC hosts instantiate cleanly
  assert_eq(bundle.gamepad_host().poll_pads().length(), 0)
  assert_true(bundle.vision_host().analyze_image(b"\x89PNG") is Ok(_))
  assert_true(
    bundle
    .now_playing_host()
    .set_info(@caps_now_playing.NowPlayingInfo::new("Track 1")),
  )
  assert_true(
    bundle
    .location_host()
    .add_geofence({ id: "hq", lat: 47.64, lon: -122.13, radius_m: 150.0, }),
  )
  assert_true(bundle.nfc_host().start_session("Tap NFC", fn(_t) { () }))
  bundle.nfc_host().stop_session()
}

///|
test "Wave A Windows honest-feedback guards (biometrics, ConPTY, health, eyedropper, file panel)" {
  let bio = WindowsBiometricsDriver::new(headless=false)
  assert_true(
    @caps_biometrics.BiometricDriver::availability(bio)
    is @caps_biometrics.BiometricStatus::Unavailable(_),
  )
  assert_true(
    @caps_biometrics.BiometricDriver::authenticate(bio, "unlock")
    is @caps_biometrics.BiometricAuthResult::Failed(_),
  )

  let pty = WindowsConPtyDriver::new(headless=false)
  assert_false(@caps_terminal.PtyDriver::is_supported(pty))
  assert_true(
    @caps_terminal.PtyDriver::spawn(
      pty,
      @caps_terminal.PtySpawnSpec::new("cmd.exe"),
    )
    is Err(_),
  )

  let health = @caps_health.HealthHost::new(
    WindowsHealthDriver::new(headless=false),
  )
  assert_false(health.is_available())
  assert_true(
    health.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L)
    is Err(_),
  )

  let eye = @caps_desktop_io.EyedropperHost::new(
    WindowsEyedropperProvider::new(headless=false),
  )
  assert_false(eye.is_supported())
  assert_true(
    eye.pick_color() is @caps_desktop_io.EyedropperResult::Unavailable(_),
  )

  let dlg = @caps_desktop_io.MemoryDialogDriver::new()
  let tmp = "app-win-fp-test.bin"
  dlg.push_response(@caps_desktop_io.DialogResult::Paths([tmp]))
  let fp = @cap_session.DialogBackedFilePanel::new(
    dlg,
    disk=windows_fs_disk_ops(),
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_write(fp, -1, 0L, b"x"),
    -1,
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_read_bytes(fp, 0, 0L, 4),
    b"",
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_open(fp, "{}"),
    "{\"opened\":true}",
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_poll_done(fp),
    Some("ready"),
  )
  assert_true(
    @cap_session.FilePanelDriver::file_panel_info(fp).contains(
      "\"name\":\"app-win-fp-test.bin\"",
    ),
  )
  if win_desktop_supported() {
    assert_eq(
      @cap_session.FilePanelDriver::file_panel_write(fp, 0, 0L, b"app-win-io"),
      10,
    )
    assert_true(
      @cap_session.FilePanelDriver::file_panel_info(fp).contains("\"size\":10"),
    )
    assert_eq(
      @cap_session.FilePanelDriver::file_panel_read_bytes(fp, 0, 0L, 10),
      b"app-win-io",
    )
    ignore(win_fs_remove(tmp, false))
  } else {
    assert_eq(
      @cap_session.FilePanelDriver::file_panel_write(fp, 0, 0L, b"app-win-io"),
      -1,
    )
    assert_eq(
      @cap_session.FilePanelDriver::file_panel_read_bytes(fp, 0, 0L, 10),
      b"",
    )
  }
}

///|
test "CapsWindows win_fs_stat, win_fs_list, win_fs_rename, win_fs_remove" {
  let ops = windows_fs_disk_ops()
  assert_true(ops.list is Some(_))
  assert_eq(win_fs_rename("", "dst"), Err("invalid path"))
  assert_eq(win_fs_rename("src", ""), Err("invalid path"))
  if !win_desktop_supported() {
    assert_eq(win_fs_stat("nonexistent/file.txt"), None)
    assert_eq(win_fs_list("nonexistent/dir"), Err("not found"))
    assert_eq(win_fs_remove("nonexistent/dir", true), Err("not found"))
    assert_eq(win_fs_rename("nonexistent/a", "nonexistent/b"), Err("not found"))
  }
}
