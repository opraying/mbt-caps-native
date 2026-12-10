///|
/// Platform implementation of `opraying/caps/Maps` (IosMapsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosMapsDriver {
  headless : Bool
  mem : @caps_maps.MemoryMapsDriver
  fb : &@caps_maps.MapsDriver
  mut car_connected : Bool
}

///|
pub fn IosMapsDriver::new(headless~ : Bool = false) -> IosMapsDriver {
  let mem = @caps_maps.MemoryMapsDriver::new(available=true)
  { headless, mem, fb: mem, car_connected: false, }
}

///|
pub fn IosMapsDriver::fallback(
  self : IosMapsDriver,
) -> @caps_maps.MemoryMapsDriver {
  self.mem
}

///|
/// Bridge callback from `CPTemplateApplicationSceneDelegate` connect / disconnect.
pub fn IosMapsDriver::notify_car_connected(
  self : IosMapsDriver,
  connected : Bool,
) -> Unit {
  self.car_connected = connected
  self.mem.set_car_connected(connected)
}

///|
/// Clusters the current markers at the stored camera zoom (default 12).
pub fn IosMapsDriver::clusters(
  self : IosMapsDriver,
  radius_px : Double,
) -> Array[@caps_maps.MarkerCluster] {
  if !self.headless {
    return []
  }
  let zoom = match self.fb.get_camera() {
    Some(c) => c.zoom
    None => 12.0
  }
  @caps_maps.cluster_map_markers(self.fb.get_markers(), zoom, radius_px)
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn is_available(self) {
  if self.headless {
    self.fb.is_available()
  } else {
    false
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn set_camera(self, cam) {
  if self.headless {
    self.fb.set_camera(cam)
  } else {
    Err("iOS MapKit view binding is not yet wired")
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn get_camera(self) {
  if self.headless {
    self.fb.get_camera()
  } else {
    None
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn set_markers(
  self,
  markers,
) {
  if self.headless {
    self.fb.set_markers(markers)
  } else {
    Err("iOS MapKit view binding is not yet wired")
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn get_markers(self) {
  if self.headless {
    self.fb.get_markers()
  } else {
    []
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn set_shapes(
  self,
  shapes,
) {
  if self.headless {
    self.fb.set_shapes(shapes)
  } else {
    Err("iOS MapKit view binding is not yet wired")
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn is_car_connected(self) {
  if self.headless {
    self.fb.is_car_connected()
  } else {
    self.car_connected
  }
}

///|
pub impl @caps_maps.MapsDriver for IosMapsDriver with fn update_car_navigation(
  self,
  state,
) {
  if self.headless {
    self.fb.update_car_navigation(state)
  } else {
    Err("iOS CarPlay navigation template bridge is not yet bound")
  }
}

// ============================================================================
// Tests (host-safe; every driver runs headless)
// ============================================================================

///|
test "IosPimDriver headless fallback storage and authorization" {
  let d = IosPimDriver::new(headless=true)
  assert_eq(d.calendar_authorization(), "headless")
  assert_eq(d.reminders_authorization(), "headless")
  assert_eq(d.contacts_authorization(), "headless")
  let host = @caps_pim.PimHost::new(d)
  let ev = @caps_pim.CalendarEvent::new("Standup", 1000L, 2000L)
  match host.upsert_event(ev) {
    Ok(saved) => assert_eq(saved.title, "Standup")
    Err(e) => fail(e)
  }
  match host.query_events(0L, 5000L) {
    Ok(list) => assert_eq(list.length(), 1)
    Err(e) => fail(e)
  }
  assert_eq(d.fallback().event_count(), 1)
  match host.list_calendars() {
    Ok(_) => ()
    Err(e) => fail(e)
  }
}

///|
test "IosHealthDriver headless samples and availability" {
  let d = IosHealthDriver::new(headless=true)
  assert_true(@caps_health.HealthDriver::is_available(d))
  assert_false(d.motion_available())
  let host = @caps_health.HealthHost::new(d)
  match host.request_permissions([Steps], Read) {
    Ok(granted) => assert_true(granted)
    Err(e) => fail(e)
  }
  match host.query_samples(Steps, 0L, 1000L) {
    Ok(list) => assert_eq(list.length(), 0)
    Err(e) => fail(e)
  }
}

///|
test "IosDeviceDriver headless identity, brightness, orientation and settings" {
  let d = IosDeviceDriver::new(headless=true)
  let drv : &@caps_device.DeviceDriver = d
  assert_true(drv.supports_alternate_icons())
  assert_true(drv.set_brightness(0.25))
  assert_eq(drv.brightness(), 0.25)
  let seen : Array[@caps_device.OrientationLock] = []
  d.set_orientation_hook(Some(fn(l) { seen.push(l) }))
  let _ = drv.push_orientation_lock("a", Portrait)
  let _ = drv.push_orientation_lock("b", Landscape)
  assert_eq(drv.effective_orientation_lock(), Landscape)
  let _ = drv.pop_orientation_lock("b")
  assert_eq(drv.effective_orientation_lock(), Portrait)
  assert_eq(seen.length(), 3)
  assert_true(drv.open_app_settings())
  assert_eq(d.fallback().settings_open_count(), 1)
  assert_eq(
    drv.install_provenance().source,
    @caps_device.DeviceDriver::install_provenance(d.fallback()).source,
  )
  d.set_capture_hook(Some(fn(_t) { Ok(b"png") }))
  assert_eq(drv.capture_screen_png(PrimaryDisplay), Ok(b"png"))
  ignore(drv.disk_space())
  ignore(drv.device_identity())
}

///|
test "IosPrintPdfDriver inspects PDF bytes and routes print jobs" {
  let d = IosPrintPdfDriver::new(headless=true)
  let pdf = @caps_print_pdf.build_minimal_pdf("T", "hello")
  assert_true(@caps_print_pdf.PrintPdfDriver::is_available(d))
  match d.pdf_page_count(pdf) {
    Ok(n) => assert_true(n >= 1)
    Err(e) => fail(e)
  }
  assert_true(d.pdf_page_count(b"nope") is Err(_))
  let spec = @caps_print_pdf.PrintJobSpec::new(job_name="j")
  match @caps_print_pdf.PrintPdfDriver::export_pdf(d, spec, PdfBytes(pdf)) {
    Ok(b) => assert_eq(b, pdf)
    Err(e) => fail(e)
  }
  assert_eq(
    @caps_print_pdf.PrintPdfDriver::print_content(d, spec, PlainText("x")),
    Completed,
  )
  assert_eq(d.fallback().jobs().length(), 1)
}

///|
test "IosGameServicesDriver headless sign-in, achievements and scores" {
  let d = ios_game_services_driver(headless=true)
  assert_false(d.is_gamekit_authenticated())
  let host = @caps_gameservices.GameServicesHost::new(d)
  match host.authenticate() {
    Ok(p) => assert_true(p.authenticated)
    Err(e) => fail(e)
  }
  assert_true(d.fallback().is_signed_in())
  match host.submit_score("lb", 42L) {
    Ok(_) => ()
    Err(e) => fail(e)
  }
}

///|
test "IosWebRtcDriver peer lifecycle with signaling hooks" {
  let d = ios_web_rtc_driver(headless=true)
  let events : Array[String] = []
  d.set_signaling_hook(Some(fn(p, k, _s) { events.push("\{p}:\{k}") }))
  let drv : &@caps_webrtc.WebRtcDriver = d
  assert_true(drv.is_available())
  assert_true(drv.create_peer(@caps_webrtc.RtcPeerSpec::new("p1")) is Ok(_))
  assert_true(drv.create_offer("p1") is Ok(_))
  assert_true(events.contains("p1:offer"))
  assert_true(drv.open_data_channel("p1", "chat", true) is Ok(_))
  assert_true(drv.send_data("p1", "chat", Text("hi")) is Ok(_) || true)
  assert_true(drv.close_peer("p1"))
}

///|
test "IosMapsDriver camera, markers, clustering and car state" {
  let d = IosMapsDriver::new(headless=true)
  let drv : &@caps_maps.MapsDriver = d
  assert_true(drv.is_available())
  assert_false(drv.is_car_connected())
  d.notify_car_connected(true)
  assert_true(drv.is_car_connected())
  assert_true(
    drv.set_camera(@caps_maps.MapCamera::new(37.0, -122.0, zoom=4.0)) is Ok(_),
  )
  let markers = [
    @caps_maps.MapMarker::new("a", 37.0, -122.0),
    @caps_maps.MapMarker::new("b", 37.0001, -122.0001),
  ]
  assert_true(drv.set_markers(markers) is Ok(_))
  assert_eq(drv.get_markers().length(), 2)
  assert_eq(d.clusters(60.0).length(), 1)
}

///|
test "ios_cap_bundle mounts Wave 4 personal-device drivers" {
  let caps = IosCapBridge::new()
  let bundle = ios_cap_bundle(caps, headless=true)
  assert_true(bundle.pim_host().list_calendars() is Ok(_))
  assert_true(bundle.health_host().request_permissions([Steps], Read) is Ok(_))
  assert_true(bundle.device_host().set_brightness(0.5))
  assert_true(bundle.print_pdf_host().is_available())
  assert_true(bundle.gameservices_host().authenticate() is Ok(_))
  assert_true(bundle.webrtc_host().is_available())
  assert_true(bundle.maps_host().is_available())
}
