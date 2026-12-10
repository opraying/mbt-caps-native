///|
/// Platform implementation of `opraying/caps/Maps` (WindowsMapsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsMapsDriver {
  priv headless : Bool
  priv fallback : @caps_maps.MemoryMapsDriver
}

///|
pub fn WindowsMapsDriver::new(
  headless~ : Bool = false,
  available~ : Bool? = None,
  car_connected~ : Bool = false,
) -> WindowsMapsDriver {
  let eff = match available {
    Some(a) => a
    None => !headless && win_desktop_supported()
  }
  {
    headless,
    fallback: @caps_maps.MemoryMapsDriver::new(available=eff, car_connected~),
  }
}

///|
pub fn WindowsMapsDriver::headless(self : WindowsMapsDriver) -> Bool {
  self.headless
}

///|
pub fn WindowsMapsDriver::fallback(
  self : WindowsMapsDriver,
) -> @caps_maps.MemoryMapsDriver {
  self.fallback
}

///|
/// Clusters the currently set markers with `@caps_maps.cluster_map_markers`
/// (greedy Web Mercator pixel clustering).
pub fn WindowsMapsDriver::clustered_markers(
  self : WindowsMapsDriver,
  zoom : Double,
  radius_px : Double,
) -> Array[@caps_maps.MarkerCluster] {
  @caps_maps.cluster_map_markers(
    @caps_maps.MapsDriver::get_markers(self.fallback),
    zoom,
    radius_px,
  )
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn is_available(self) {
  if self.headless {
    @caps_maps.MapsDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn set_camera(
  self,
  camera,
) {
  if self.headless {
    @caps_maps.MapsDriver::set_camera(self.fallback, camera)
  } else {
    Err("Windows native maps surface is not yet bound")
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn get_camera(self) {
  if self.headless {
    @caps_maps.MapsDriver::get_camera(self.fallback)
  } else {
    None
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn set_markers(
  self,
  markers,
) {
  if self.headless {
    @caps_maps.MapsDriver::set_markers(self.fallback, markers)
  } else {
    Err("Windows native maps surface is not yet bound")
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn get_markers(self) {
  if self.headless {
    @caps_maps.MapsDriver::get_markers(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn set_shapes(
  self,
  shapes,
) {
  if self.headless {
    @caps_maps.MapsDriver::set_shapes(self.fallback, shapes)
  } else {
    Err("Windows native maps surface is not yet bound")
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn is_car_connected(
  self,
) {
  if self.headless {
    @caps_maps.MapsDriver::is_car_connected(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_maps.MapsDriver for WindowsMapsDriver with fn update_car_navigation(
  self,
  state,
) {
  if self.headless {
    @caps_maps.MapsDriver::update_car_navigation(self.fallback, state)
  } else {
    Err("Windows has no native car projection bridge")
  }
}

// ---------------------------------------------------------------------------
// Inline unit tests (host-safe: headless / explicit availability)
// ---------------------------------------------------------------------------

///|
test "WindowsPimDriver headless in-process calendar, contacts and reminders" {
  let d = WindowsPimDriver::new(headless=true, available=Some(true))
  assert_true(d.headless())
  let cals = @caps_pim.PimDriver::list_calendars(d)
  assert_true(cals is Ok(_))
  let ev = @caps_pim.CalendarEvent::new("Standup", 1000L, 2000L)
  assert_true(@caps_pim.PimDriver::upsert_event(d, ev) is Ok(_))
  match @caps_pim.PimDriver::query_events(d, 0L, 5000L) {
    Ok(events) => assert_eq(events.length(), 1)
    Err(e) => fail("query_events failed: \{e}")
  }
  let contact = @caps_pim.ContactRecord::new(
    given_name="Ada",
    family_name="Lovelace",
  )
  assert_true(@caps_pim.PimDriver::upsert_contact(d, contact) is Ok(_))
  match @caps_pim.PimDriver::search_contacts(d, "Ada") {
    Ok(found) => assert_eq(found.length(), 1)
    Err(e) => fail("search_contacts failed: \{e}")
  }
  let rem = @caps_pim.ReminderItem::new("Buy milk")
  assert_true(@caps_pim.PimDriver::upsert_reminder(d, rem) is Ok(_))
  match @caps_pim.PimDriver::list_reminders(d, true) {
    Ok(items) => assert_eq(items.length(), 1)
    Err(e) => fail("list_reminders failed: \{e}")
  }
  let off = WindowsPimDriver::new(headless=true, available=Some(false))
  assert_true(@caps_pim.PimDriver::list_calendars(off) is Err(_))
}

///|
test "WindowsHealthDriver unavailable by default and in-process samples when enabled" {
  let off = WindowsHealthDriver::new(headless=true)
  assert_false(@caps_health.HealthDriver::is_available(off))
  let d = WindowsHealthDriver::new(headless=true, available=true)
  assert_true(@caps_health.HealthDriver::is_available(d))
  assert_true(
    @caps_health.HealthDriver::request_permissions(
      d,
      [@caps_health.HealthMetricKind::Steps],
      @caps_health.HealthPermissionMode::ReadWrite,
    )
    is Ok(_),
  )
  let sample = @caps_health.HealthSample::new(
    @caps_health.HealthMetricKind::Steps,
    120.0,
    0L,
    10L,
  )
  assert_true(@caps_health.HealthDriver::write_sample(d, sample) is Ok(_))
  match
    @caps_health.HealthDriver::query_samples(
      d,
      @caps_health.HealthMetricKind::Steps,
      0L,
      100L,
    ) {
    Ok(rows) => assert_eq(rows.length(), 1)
    Err(e) => fail("query_samples failed: \{e}")
  }
  let got : Ref[Int32] = { val: 0, }
  match @caps_health.HealthDriver::watch_steps(d, fn(_s) { got.val += 1 }) {
    Ok(id) => assert_true(@caps_health.HealthDriver::stop_watch(d, id))
    Err(e) => fail("watch_steps failed: \{e}")
  }
}

///|
test "WindowsDeviceDriver headless fallback, scoped orientation locks and pointer-lock hook" {
  let d = WindowsDeviceDriver::new(headless=true)
  assert_true(d.headless())
  // identity + disk space come from the in-process fallback when headless.
  assert_eq(
    @caps_device.DeviceDriver::device_identity(d),
    @caps_device.DeviceDriver::device_identity(
      @caps_device.MemoryDeviceDriver::new(),
    ),
  )
  assert_eq(
    @caps_device.DeviceDriver::disk_space(d),
    @caps_device.DeviceDriver::disk_space(
      @caps_device.MemoryDeviceDriver::new(),
    ),
  )
  // settings launcher
  assert_true(@caps_device.DeviceDriver::open_app_settings(d))
  assert_eq(d.fallback().settings_open_count(), 1)
  // scoped orientation stack
  assert_eq(
    @caps_device.DeviceDriver::effective_orientation_lock(d),
    @caps_device.OrientationLock::Unspecified,
  )
  assert_eq(
    @caps_device.DeviceDriver::push_orientation_lock(
      d,
      "video",
      @caps_device.OrientationLock::Landscape,
    ),
    @caps_device.OrientationLock::Landscape,
  )
  assert_eq(
    @caps_device.DeviceDriver::push_orientation_lock(
      d,
      "modal",
      @caps_device.OrientationLock::Portrait,
    ),
    @caps_device.OrientationLock::Portrait,
  )
  assert_eq(d.orientation_scope_count(), 2)
  assert_eq(
    @caps_device.DeviceDriver::pop_orientation_lock(d, "modal"),
    @caps_device.OrientationLock::Landscape,
  )
  assert_eq(
    @caps_device.DeviceDriver::pop_orientation_lock(d, "video"),
    @caps_device.OrientationLock::Unspecified,
  )
  assert_eq(d.orientation_scope_count(), 0)
  // headless pointer lock tracks state in the fallback
  assert_true(@caps_device.DeviceDriver::set_pointer_lock(d, true))
  assert_true(@caps_device.DeviceDriver::is_pointer_locked(d))
  // injected pointer-lock hook wins and can refuse
  let calls : Ref[Int32] = { val: 0, }
  let hooked = WindowsDeviceDriver::new(
    headless=true,
    pointer_lock_hook=Some(fn(_locked) {
      calls.val += 1
      true
    }),
  )
  assert_true(@caps_device.DeviceDriver::set_pointer_lock(hooked, true))
  assert_true(@caps_device.DeviceDriver::is_pointer_locked(hooked))
  assert_true(@caps_device.DeviceDriver::set_pointer_lock(hooked, false))
  assert_false(@caps_device.DeviceDriver::is_pointer_locked(hooked))
  assert_eq(calls.val, 2)
  let refusing = WindowsDeviceDriver::new(
    headless=true,
    pointer_lock_hook=Some(fn(_l) { false }),
  )
  assert_false(@caps_device.DeviceDriver::set_pointer_lock(refusing, true))
  assert_false(@caps_device.DeviceDriver::is_pointer_locked(refusing))
  // explicit identity override
  let ident = @caps_device.DeviceIdentity::new(
    device_name="box",
    device_model="m1",
    os_version="1.0",
  )
  let named = WindowsDeviceDriver::new(headless=true, identity=Some(ident))
  assert_eq(@caps_device.DeviceDriver::device_identity(named), ident)
  // Win32 settings deep link
  assert_eq(d.app_settings_uri(), "ms-settings:appsfeatures-app")
  assert_eq(WINDOWS_APP_SETTINGS_URI, "ms-settings:appsfeatures-app")
  assert_eq(win_u64_to_i64_saturating(5UL), 5L)
  assert_eq(
    win_u64_to_i64_saturating(0xFFFFFFFFFFFFFFFFUL),
    9223372036854775807L,
  )
}

///|
test "WindowsPrintPdfDriver export, validation, hook and headless job log" {
  let d = WindowsPrintPdfDriver::new(headless=true)
  assert_true(d.headless())
  let spec = @caps_print_pdf.PrintJobSpec::new(job_name="Report")
  match
    @caps_print_pdf.PrintPdfDriver::export_pdf(
      d,
      spec,
      @caps_print_pdf.PrintContent::PlainText("hello\nworld"),
    ) {
    Ok(bytes) =>
      match @caps_print_pdf.inspect_pdf_bytes(bytes) {
        Ok(info) => {
          assert_eq(info.page_count, 1)
          assert_false(info.is_encrypted)
        }
        Err(e) => fail("inspect_pdf_bytes failed: \{e}")
      }
    Err(e) => fail("export_pdf failed: \{e}")
  }
  // HTML export strips markup before typesetting
  assert_true(
    @caps_print_pdf.PrintPdfDriver::export_pdf(
      d,
      spec,
      @caps_print_pdf.PrintContent::Html("<p>hi</p>"),
    )
    is Ok(_),
  )
  // PNG export is unsupported, invalid PDFs and bad specs are rejected
  assert_true(
    @caps_print_pdf.PrintPdfDriver::export_pdf(
      d,
      spec,
      @caps_print_pdf.PrintContent::ImagePng(b"\x89PNG\x0d\x0a\x1a\x0a"),
    )
    is Err(_),
  )
  assert_true(
    @caps_print_pdf.PrintPdfDriver::export_pdf(
      d,
      spec,
      @caps_print_pdf.PrintContent::PdfBytes(b"not a pdf"),
    )
    is Err(_),
  )
  let bad = @caps_print_pdf.PrintJobSpec::new(job_name="Bad", copies=0)
  assert_true(
    @caps_print_pdf.PrintPdfDriver::print_content(
      d,
      bad,
      @caps_print_pdf.PrintContent::PlainText("x"),
    )
    is Failed(_),
  )
  // headless print records a job in the fallback log
  assert_eq(
    @caps_print_pdf.PrintPdfDriver::print_content(
      d,
      spec,
      @caps_print_pdf.PrintContent::PlainText("page"),
    ),
    @caps_print_pdf.PrintResult::Completed,
  )
  assert_eq(d.fallback().jobs().length(), 1)
  // injected print hook takes precedence
  let hooked = WindowsPrintPdfDriver::new(
    headless=true,
    print_hook=Some(fn(_s, _c) { Cancelled }),
  )
  assert_true(@caps_print_pdf.PrintPdfDriver::is_available(hooked))
  assert_eq(
    @caps_print_pdf.PrintPdfDriver::print_content(
      hooked,
      spec,
      @caps_print_pdf.PrintContent::PlainText("page"),
    ),
    @caps_print_pdf.PrintResult::Cancelled,
  )
}

///|
test "WindowsGameServicesDriver authenticate, achievements and overlays" {
  let off = WindowsGameServicesDriver::new(headless=true)
  assert_false(@caps_gameservices.GameServicesDriver::is_available(off))
  let d = WindowsGameServicesDriver::new(headless=true, available=true)
  assert_true(@caps_gameservices.GameServicesDriver::is_available(d))
  match @caps_gameservices.GameServicesDriver::authenticate(d) {
    Ok(p) => assert_true(p.authenticated)
    Err(e) => fail("authenticate failed: \{e}")
  }
  match
    @caps_gameservices.GameServicesDriver::report_achievement(
      d, "first_win", 100.0,
    ) {
    Ok(p) => assert_true(p.unlocked)
    Err(e) => fail("report_achievement failed: \{e}")
  }
  assert_true(
    @caps_gameservices.GameServicesDriver::submit_score(d, "hi", 42L) is Ok(_),
  )
  assert_true(
    @caps_gameservices.GameServicesDriver::show_achievements_overlay(d),
  )
  assert_true(
    @caps_gameservices.GameServicesDriver::show_leaderboard_overlay(d, "hi"),
  )
}

///|
test "WindowsWebRtcDriver peer lifecycle over the in-process fallback" {
  let off = WindowsWebRtcDriver::new(headless=true)
  assert_false(@caps_webrtc.WebRtcDriver::is_available(off))
  let d = WindowsWebRtcDriver::new(headless=true, available=Some(true))
  assert_true(@caps_webrtc.WebRtcDriver::is_available(d))
  let spec = @caps_webrtc.RtcPeerSpec::new("peer-1", ice_servers=[
    @caps_webrtc.IceServer::new(["stun:stun.example.org:3478"]),
  ])
  assert_true(@caps_webrtc.WebRtcDriver::create_peer(d, spec) is Ok(_))
  assert_true(@caps_webrtc.WebRtcDriver::create_offer(d, "peer-1") is Ok(_))
  assert_true(
    @caps_webrtc.WebRtcDriver::open_data_channel(d, "peer-1", "chat", true)
    is Ok(_),
  )
  assert_true(@caps_webrtc.WebRtcDriver::peer_state(d, "peer-1") is Some(_))
  assert_true(@caps_webrtc.WebRtcDriver::close_peer(d, "peer-1"))
}

///|
test "WindowsMapsDriver camera, markers and clustering" {
  let off = WindowsMapsDriver::new(headless=true)
  assert_false(@caps_maps.MapsDriver::is_available(off))
  let d = WindowsMapsDriver::new(headless=true, available=Some(true))
  assert_true(@caps_maps.MapsDriver::is_available(d))
  assert_true(
    @caps_maps.MapsDriver::set_camera(
      d,
      @caps_maps.MapCamera::new(37.77, -122.42),
    )
    is Ok(_),
  )
  assert_true(@caps_maps.MapsDriver::get_camera(d) is Some(_))
  let markers = [
    @caps_maps.MapMarker::new("a", 37.7749, -122.4194, title="A"),
    @caps_maps.MapMarker::new("b", 37.7750, -122.4195, title="B"),
    @caps_maps.MapMarker::new("c", 37.7751, -122.4193, title="C"),
  ]
  assert_true(@caps_maps.MapsDriver::set_markers(d, markers) is Ok(_))
  assert_eq(@caps_maps.MapsDriver::get_markers(d).length(), 3)
  assert_eq(d.clustered_markers(2.0, 60.0).length(), 1)
  assert_true(d.clustered_markers(20.0, 4.0).length() > 1)
  assert_false(@caps_maps.MapsDriver::is_car_connected(d))
}

///|
test "windows_cap_bundle mounts all seven Wave 4 personal-device drivers" {
  let caps = Win32CapBridge::new(headless=true)
  let bundle = windows_cap_bundle(caps, headless=true)
  // PIM: desktop headless -> unavailable
  assert_true(bundle.pim_host().list_calendars() is Err(_))
  // Health: unavailable on Windows by default
  assert_false(bundle.health_host().is_available())
  // Device: headless fallback + scoped orientation lock
  let dev = bundle.device_host()
  assert_true(dev.open_app_settings())
  assert_true(dev.set_pointer_lock(true))
  // Print/PDF: headless job log
  let pdf = bundle.print_pdf_host()
  assert_true(pdf.is_available())
  assert_true(
    pdf.export_pdf(
      @caps_print_pdf.PrintJobSpec::new(job_name="Doc"),
      @caps_print_pdf.PrintContent::PlainText("hello"),
    )
    is Ok(_),
  )
  // Game services / WebRTC / Maps: unavailable when headless
  assert_false(bundle.gameservices_host().is_available())
  assert_false(bundle.webrtc_host().is_available())
  assert_false(bundle.maps_host().is_available())
}
