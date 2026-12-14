///|
test "IosWindowManager and IosAudioOutputDriver headless defaults without UiKitToolkitDriver" {
  let iwm = IosWindowManager::new(
    viewport_metrics=IosViewportMetrics::new(
      width=414.0,
      height=896.0,
      scale=3.0,
      safe_area=(44.0, 0.0, 34.0, 0.0),
    ),
  )
  let displays = @caps_window.WindowManagerDriver::list_displays(iwm)
  assert_eq(displays.length(), 1)
  assert_eq(displays[0].bounds.width, 414.0)
  assert_eq(displays[0].bounds.height, 896.0)
  assert_eq(displays[0].scale_factor, 3.0)
  assert_eq(displays[0].work_area.y, 44.0)
  assert_eq(displays[0].work_area.height, 818.0)
  assert_true(
    @caps_window.WindowManagerDriver::open_window(
      iwm,
      @caps_window.SecondaryWindowSpec::new("sec"),
    )
    is Err(_),
  )

  let adrv = IosAudioOutputDriver::new(headless=true)
  assert_eq(@caps_audio.AudioOutputDriver::is_supported(adrv), true)
  assert_eq(
    @caps_audio.AudioOutputDriver::backend_name(adrv),
    "audiotoolbox-ios",
  )
  let ahost = @caps_audio.AudioHost::new(adrv)
  let ctx = ahost.create_context(48000.0, 2, 0)
  assert_true(ctx > 0)
  assert_eq(ahost.active_stream_count(), 1)
  ahost.close_all()
  assert_eq(ahost.active_stream_count(), 0)
}

///|
test "Slice AE iOS Crypto & Notification drivers" {
  let sess = @caps_crypto.CryptoSession::new(IosCryptoDriver::new())
  assert_eq(sess.get_random_values(24).length(), 24)
  let notif = @caps_desktop_io.NotificationHost::new(
    IosNotificationDriver::new(),
  )
  notif.show({
    id: "ios-n1",
    title: "Hello",
    body: "World",
    subtitle: None,
    silent: false,
    actions: [],
  })
  assert_eq(notif.active_count(), 1)
  notif.close_all()
  assert_eq(notif.active_count(), 0)
}

///|
test "Slice AM iOS IosDialogDriver, RGBA clipboard, and NSURLSessionWebSocketTask bridge" {
  let dlg = @caps_desktop_io.DialogHost::new(
    IosDialogDriver::new(headless=true),
  )
  assert_eq(
    dlg.message_box({
      kind: @caps_desktop_io.MessageBoxKind::Info,
      title: "iOS",
      message: "Confirm",
      detail: None,
      buttons: ["OK"],
      default_id: 0,
      cancel_id: 0,
    }),
    None,
  )

  let caps = IosCapBridge::new()
  assert_false(caps.clipboard_write_rgba(0, 2, b"\x00\x01\x02\x03"))
  assert_false(caps.clipboard_write_rgba(2, 2, b"\x00\x01"))
  let rgba = Bytes::from_array([
    b'\x10', b'\x20', b'\x30', b'\xff', b'\xaa', b'\xbb', b'\xcc', b'\x80',
  ])
  assert_true(caps.clipboard_write_rgba(2, 1, rgba))
  if !@UIKit.is_uikit_available() {
    assert_true(caps.clipboard_has_image())
    assert_eq(caps.clipboard_read_rgba(), Some((2, 1, rgba)))
  }
  assert_eq(caps.io_open("http", "https://example.com", ""), -1)
  assert_eq(caps.io_open("ws", "", ""), -1)
  assert_eq(caps.io_poll(), None)
  caps.io_consume(1)
  assert_eq(caps.io_bytes(1), None)
}

///|
test "iOS Wave 2 edge pop, biometrics, camera, and PiP host-safe paths" {
  let p = compute_edge_pop_progress(200.0, 120.0, 400.0, true)
  assert_eq(p.progress, 0.5)
  assert_eq(p.committed, true)
  let bio = IosBiometricsDriver::new(headless=true)
  assert_eq(
    @caps_biometrics.BiometricDriver::authenticate(bio, "unlock"),
    @caps_biometrics.BiometricAuthResult::Authenticated,
  )
  let pip = IosPipController::new(headless=true)
  assert_false(pip.is_supported())

  let sdrv = IosSensorDriver::new(headless=true)
  let sh = @caps_sensors.SensorHost::new(sdrv)
  assert_true(sh.is_supported(@caps_sensors.Pedometer))
  sdrv.push_simulated_sample(
    @caps_sensors.default_simulated_sample(@caps_sensors.Pedometer),
  )
  sh.start(@caps_sensors.Pedometer) catch {
    err => fail("\{err}")
  }
  assert_eq(sh.poll_kind(@caps_sensors.Pedometer).length(), 1)
  assert_eq(sh.stop_all(), 1)
  assert_false(
    @caps_desktop_io.EyedropperProvider::is_supported(ios_eyedropper_provider()),
  )
  assert_false(@caps_updater.UpdaterDriver::is_supported(ios_updater_driver()))
}

///|
test "ios_sanitize_save_filename strips path traversal and directory prefixes" {
  assert_eq(ios_sanitize_save_filename(""), "document.bin")
  assert_eq(ios_sanitize_save_filename("   "), "document.bin")
  assert_eq(ios_sanitize_save_filename("."), "document.bin")
  assert_eq(ios_sanitize_save_filename(".."), "document.bin")
  assert_eq(ios_sanitize_save_filename("../"), "document.bin")
  assert_eq(ios_sanitize_save_filename("foo/.."), "document.bin")
  assert_eq(ios_sanitize_save_filename("../Documents/app.sqlite"), "app.sqlite")
  assert_eq(ios_sanitize_save_filename("exports/report.csv"), "report.csv")
  assert_eq(ios_sanitize_save_filename("foo\\bar\\notes.txt"), "notes.txt")
  assert_eq(ios_sanitize_save_filename("report.pdf"), "report.pdf")
  assert_eq(ios_sanitize_save_filename("foo\u{0}bar.txt"), "foobar.txt")
  assert_eq(ios_sanitize_save_filename("\u{0}"), "document.bin")
  assert_eq(ios_sanitize_save_filename(".\u{0}."), "document.bin")
  assert_eq(
    ios_sanitize_save_filename("../\u{0}a\u{01}b\u{1f}c\u{7f}.txt"),
    "abc.txt",
  )
  assert_eq(ios_sanitize_save_filename("a\nb\rc\td.txt"), "abcd.txt")
}

///|
test "ios_scoped_urls FIFO eviction at 4096 and unregister" {
  ios_scoped_urls.clear()
  ios_scoped_url_order.clear()
  for i = 0; i < 100; i = i + 1 {
    let p = "/tmp/ios-multi-\{i}.txt"
    ios_register_scoped_url(p, @Foundation.NSURL::file_url_with_path(p))
  }
  assert_eq(ios_scoped_urls.length(), 100)
  assert_true(ios_lookup_scoped_url("/tmp/ios-multi-0.txt") is Some(_))
  assert_true(ios_lookup_scoped_url("/tmp/ios-multi-99.txt") is Some(_))

  for i = 100; i < IOS_SCOPED_URL_MAX; i = i + 1 {
    let p = "/tmp/ios-multi-\{i}.txt"
    ios_register_scoped_url(p, @Foundation.NSURL::file_url_with_path(p))
  }
  assert_eq(ios_scoped_urls.length(), IOS_SCOPED_URL_MAX)
  // Registering one more evicts only the oldest entry (0), keeping 1..4095 + 4096
  let extra = "/tmp/ios-multi-4096.txt"
  ios_register_scoped_url(extra, @Foundation.NSURL::file_url_with_path(extra))
  assert_eq(ios_scoped_urls.length(), IOS_SCOPED_URL_MAX)
  assert_true(ios_lookup_scoped_url("/tmp/ios-multi-0.txt") is None)
  assert_true(ios_lookup_scoped_url("/tmp/ios-multi-1.txt") is Some(_))
  assert_true(ios_lookup_scoped_url(extra) is Some(_))

  ios_unregister_scoped_url("/tmp/ios-multi-1.txt")
  assert_true(ios_lookup_scoped_url("/tmp/ios-multi-1.txt") is None)
  assert_eq(ios_scoped_urls.length(), IOS_SCOPED_URL_MAX - 1)
  ios_scoped_urls.clear()
  ios_scoped_url_order.clear()
}

///|
test "ios_stage_save_temp creates unique per-save subdirs and ios_open_content_types maps filters/dirs" {
  let (d1, p1, _) = ios_stage_save_temp("report.txt").unwrap()
  let (d2, p2, _) = ios_stage_save_temp("report.txt").unwrap()
  assert_true(d1 != d2)
  assert_true(p1 != p2)
  assert_true(p1.has_suffix("/report.txt"))
  assert_true(p2.has_suffix("/report.txt"))
  assert_true(fs_stat(p1) is Some((false, 0L, _)))
  assert_true(fs_stat(p2) is Some((false, 0L, _)))
  assert_eq(fs_remove(d1, true), Ok(()))
  assert_eq(fs_remove(d2, true), Ok(()))
  assert_true(fs_stat(d1) is None)
  assert_true(fs_stat(d2) is None)

  let spec_dir : @caps_desktop_io.OpenFileDialogSpec = {
    title: "Pick",
    default_path: None,
    button_label: None,
    filters: [{ name: "PNG", extensions: [".png"], }],
    multi_select: true,
    can_choose_directories: true,
    can_choose_files: true,
  }
  let types = ios_open_content_types(spec_dir)
  let ids = types.map(fn(t) { t.identifier_str() })
  assert_true(ids.contains("public.folder"))
  assert_true(ids.contains("public.png"))
}
