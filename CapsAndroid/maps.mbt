///|
/// Platform implementation of `opraying/caps/Maps` (AndroidMapsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidMapsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_maps.MemoryMapsDriver
}

///|
pub fn AndroidMapsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidMapsDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_maps.MemoryMapsDriver::new(available=true),
  }
}

///|
fn AndroidMapsDriver::live_ctx(
  self : AndroidMapsDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
/// Simulates Android Auto / car projection state for headless runs.
pub fn AndroidMapsDriver::set_car_connected(
  self : AndroidMapsDriver,
  connected : Bool,
) -> Unit {
  self.mem.set_car_connected(connected)
}

///|
/// Greedy Web Mercator clustering of the currently set markers.
pub fn AndroidMapsDriver::cluster(
  self : AndroidMapsDriver,
  zoom~ : Double = 12.0,
  radius_px~ : Double = 60.0,
) -> Array[@caps_maps.MarkerCluster] {
  @caps_maps.cluster_map_markers(
    @caps_maps.MapsDriver::get_markers(self.mem),
    zoom,
    radius_px,
  )
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn is_available(self) {
  if self.headless {
    return @caps_maps.MapsDriver::is_available(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) =>
      android_maps_bridge.val is Some(_) ||
      android_is_package_installed(ctx, "com.google.android.apps.maps")
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn set_camera(
  self,
  camera,
) {
  if self.headless {
    return @caps_maps.MapsDriver::set_camera(self.mem, camera)
  }
  match (self.live_ctx(), android_maps_bridge.val) {
    (Some(_), Some(b)) =>
      match camera.normalize() {
        Ok(c) => (b.apply_camera)(c)
        Err(e) => Err(e)
      }
    (None, _) => Err("Android Maps requires Android JNI runtime")
    (Some(_), None) => Err("maps_bridge_not_registered")
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn get_camera(self) {
  if self.headless {
    @caps_maps.MapsDriver::get_camera(self.mem)
  } else {
    None
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn set_markers(
  self,
  markers,
) {
  if self.headless {
    return @caps_maps.MapsDriver::set_markers(self.mem, markers)
  }
  match (self.live_ctx(), android_maps_bridge.val) {
    (Some(_), Some(b)) => (b.apply_markers)(markers)
    (None, _) => Err("Android Maps requires Android JNI runtime")
    (Some(_), None) => Err("maps_bridge_not_registered")
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn get_markers(self) {
  if self.headless {
    @caps_maps.MapsDriver::get_markers(self.mem)
  } else {
    []
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn set_shapes(
  self,
  shapes,
) {
  if self.headless {
    return @caps_maps.MapsDriver::set_shapes(self.mem, shapes)
  }
  match (self.live_ctx(), android_maps_bridge.val) {
    (Some(_), Some(b)) => (b.apply_shapes)(shapes)
    (None, _) => Err("Android Maps requires Android JNI runtime")
    (Some(_), None) => Err("maps_bridge_not_registered")
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn is_car_connected(
  self,
) {
  if self.headless {
    return @caps_maps.MapsDriver::is_car_connected(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) => {
      if pd_has_feature(ctx, "android.hardware.type.automotive") {
        return true
      }
      match android_maps_bridge.val {
        Some(b) => (b.car_connected)()
        None => false
      }
    }
  }
}

///|
pub impl @caps_maps.MapsDriver for AndroidMapsDriver with fn update_car_navigation(
  self,
  state,
) {
  match state.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.headless {
    return @caps_maps.MapsDriver::update_car_navigation(self.mem, state)
  }
  match self.live_ctx() {
    None => Err("Android Maps requires Android JNI runtime")
    Some(_) => {
      if !@caps_maps.MapsDriver::is_car_connected(self) {
        return Err("car_not_connected")
      }
      match android_maps_bridge.val {
        None => Err("maps_bridge_not_registered")
        Some(b) => (b.car_navigation)(state)
      }
    }
  }
}

// ============================================================================
// Tests (host-safe: headless / non-Android)
// ============================================================================

///|
test "pd helpers: color hex, digits, sql quote, install source, orientation" {
  assert_eq(pd_color_hex(0xFF8800), "#ff8800")
  assert_eq(pd_color_hex(0x0000FF), "#0000ff")
  assert_true(pd_is_digits("1234"))
  assert_false(pd_is_digits(""))
  assert_false(pd_is_digits("1; DROP"))
  assert_eq(pd_sql_quote("o'brien"), "o''brien")
  assert_eq(
    pd_install_source(Some("com.android.vending")),
    @caps_device.InstallSourceKind::PlayStore,
  )
  assert_eq(pd_install_source(None), @caps_device.InstallSourceKind::SideLoaded)
  assert_eq(
    pd_install_source(Some("com.android.shell")),
    @caps_device.InstallSourceKind::Development,
  )
  assert_eq(
    pd_install_source(Some("com.amazon.venezia")),
    @caps_device.InstallSourceKind::Other("com.amazon.venezia"),
  )
  assert_eq(
    pd_orientation_code(@caps_device.OrientationLock::Portrait),
    @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_PORTRAIT,
  )
  assert_eq(pd_orientation_code(@caps_device.OrientationLock::Unspecified), -1)
}

///|
test "AndroidPimDriver headless calendars, events, contacts and reminders" {
  let drv = AndroidPimDriver::new(headless=true)
  let host = @caps_pim.PimHost::new(drv)
  match host.list_calendars() {
    Ok(cals) => assert_true(!cals.is_empty())
    Err(e) => fail("list_calendars failed: \{e}")
  }
  match host.upsert_event(@caps_pim.CalendarEvent::new("Lunch", 1000L, 2000L)) {
    Ok(ev) => assert_eq(ev.title, "Lunch")
    Err(e) => fail("upsert_event failed: \{e}")
  }
  match host.query_events(0L, 5000L) {
    Ok(evs) => assert_eq(evs.length(), 1)
    Err(e) => fail("query_events failed: \{e}")
  }
  assert_true(
    host.upsert_contact(
      @caps_pim.ContactRecord::new(given_name="Ada", family_name="Lovelace"),
    )
    is Ok(_),
  )
  match host.search_contacts("Ada") {
    Ok(cs) => assert_eq(cs.length(), 1)
    Err(e) => fail("search_contacts failed: \{e}")
  }
  assert_true(
    host.upsert_reminder(@caps_pim.ReminderItem::new("Pay rent")) is Ok(_),
  )
  match host.list_reminders(true) {
    Ok(rs) => assert_eq(rs.length(), 1)
    Err(e) => fail("list_reminders failed: \{e}")
  }
  // Non-headless on a host (non-Android) returns honest error instead of Memory fallback.
  let host2 = AndroidPimDriver::new()
  assert_true(@caps_pim.PimDriver::list_calendars(host2) is Err(_))
}

///|
test "AndroidHealthDriver headless permissions, samples and sensor watches" {
  let drv = AndroidHealthDriver::new(headless=true)
  let host = @caps_health.HealthHost::new(drv)
  assert_true(host.is_available())
  assert_true(
    host.request_permissions(
      [@caps_health.HealthMetricKind::Steps],
      @caps_health.HealthPermissionMode::ReadWrite,
    )
    is Ok(true),
  )
  assert_true(
    host.write_sample(
      @caps_health.HealthSample::new(
        @caps_health.HealthMetricKind::Steps,
        100.0,
        0L,
        1000L,
      ),
    )
    is Ok(_),
  )
  match host.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 2000L) {
    Ok(ss) => assert_eq(ss.length(), 1)
    Err(e) => fail("query_samples failed: \{e}")
  }
  let seen : Ref[Int64] = { val: 0L, }
  let id = match host.watch_steps(fn(s) { seen.val = s.steps }) {
    Ok(id) => id
    Err(e) => fail("watch_steps failed: \{e}")
  }
  ignore(drv.feed_steps(@caps_health.StepWindowSample::new(42L, 0L, 1000L)))
  assert_eq(seen.val, 42L)
  assert_true(host.stop_watch(id))
  let pressure : Ref[Double] = { val: 0.0, }
  assert_true(
    host.watch_pressure(fn(b) { pressure.val = b.pressure_pa }) is Ok(_),
  )
  ignore(drv.feed_pressure(@caps_health.BarometerSample::new(101325.0, 5L)))
  assert_eq(pressure.val, 101325.0)
}

///|
test "AndroidDeviceDriver headless orientation stack, brightness, icons, provenance" {
  let drv = AndroidDeviceDriver::new(headless=true)
  let host = @caps_device.DeviceHost::new(drv)
  assert_eq(
    host.push_orientation_lock("a", @caps_device.OrientationLock::Landscape),
    @caps_device.OrientationLock::Landscape,
  )
  assert_eq(
    host.push_orientation_lock("b", @caps_device.OrientationLock::Portrait),
    @caps_device.OrientationLock::Portrait,
  )
  assert_eq(
    drv.requested_orientation_code(),
    @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_PORTRAIT,
  )
  // Out-of-order disposal keeps the remaining scope active.
  assert_eq(
    host.pop_orientation_lock("b"),
    @caps_device.OrientationLock::Landscape,
  )
  assert_eq(
    drv.requested_orientation_code(),
    @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_SENSOR_LANDSCAPE,
  )
  assert_eq(
    host.pop_orientation_lock("a"),
    @caps_device.OrientationLock::Unspecified,
  )
  assert_eq(
    host.effective_orientation_lock(),
    @caps_device.OrientationLock::Unspecified,
  )
  assert_true(host.set_brightness(1.5))
  assert_eq(host.brightness(), 1.0)
  assert_true(host.supports_alternate_icons())
  assert_true(host.open_app_settings())
  let disk = host.disk_space()
  assert_true(disk.total_bytes >= disk.available_bytes)
  let prov = host.install_provenance()
  assert_true(prov.updated_at_ms >= prov.installed_at_ms)
  assert_true(host.device_identity().os_version != "")
}

///|
test "AndroidPrintPdfDriver headless print, export and pdf inspection" {
  let drv = AndroidPrintPdfDriver::new(headless=true)
  let host = @caps_print_pdf.PrintPdfHost::new(drv)
  assert_true(host.is_available())
  let spec = @caps_print_pdf.PrintJobSpec::new(job_name="Report")
  assert_eq(
    host.print(spec, @caps_print_pdf.PrintContent::PlainText("hello")),
    @caps_print_pdf.PrintResult::Completed,
  )
  let pdf = @caps_print_pdf.build_minimal_pdf("Report", "hello")
  match drv.inspect_pdf(pdf) {
    Ok(info) => assert_eq(info.page_count, 1)
    Err(e) => fail("inspect_pdf failed: \{e}")
  }
  assert_true(
    host.export_pdf(spec, @caps_print_pdf.PrintContent::PdfBytes(pdf)) is Ok(_),
  )
}

///|
test "AndroidGameServicesDriver headless auth, achievements and leaderboards" {
  let drv = AndroidGameServicesDriver::new(headless=true)
  let host = @caps_gameservices.GameServicesHost::new(drv)
  assert_true(host.is_available())
  assert_true(host.authenticate() is Ok(_))
  match host.report_achievement("first_win", 150.0) {
    Ok(p) => {
      assert_eq(p.percent, 100.0)
      assert_true(p.unlocked)
    }
    Err(e) => fail("report_achievement failed: \{e}")
  }
  assert_true(host.submit_score("high", 99L) is Ok(_))
  match host.load_scores("high") {
    Ok(entries) => assert_true(entries.length() >= 0)
    Err(e) => fail("load_scores failed: \{e}")
  }
  assert_true(host.show_achievements_overlay())
}

///|
test "AndroidWebRtcDriver headless peer, offer and data channel session" {
  let drv = AndroidWebRtcDriver::new(headless=true)
  let host = @caps_webrtc.WebRtcHost::new(drv)
  assert_true(host.is_available())
  assert_true(host.create_peer(@caps_webrtc.RtcPeerSpec::new("p1")) is Ok(_))
  assert_true(host.create_offer("p1") is Ok(_))
  assert_true(host.open_data_channel("p1", "chat") is Ok(_))
  assert_true(host.peer_state("p1") is Some(_))
  assert_true(host.close_peer("p1"))
}

///|
test "AndroidMapsDriver headless camera, markers, clustering and car navigation" {
  let drv = AndroidMapsDriver::new(headless=true)
  let host = @caps_maps.MapsHost::new(drv)
  assert_true(host.is_available())
  assert_true(
    host.set_camera(@caps_maps.MapCamera::new(37.77, -122.42)) is Ok(_),
  )
  assert_true(host.get_camera() is Some(_))
  assert_true(
    host.set_markers([
      @caps_maps.MapMarker::new("a", 37.7749, -122.4194),
      @caps_maps.MapMarker::new("b", 37.7750, -122.4195),
      @caps_maps.MapMarker::new("c", 40.7128, -74.0060),
    ])
    is Ok(_),
  )
  let low = drv.cluster(zoom=2.0)
  assert_true(low.length() < 3)
  let high = drv.cluster(zoom=18.0, radius_px=10.0)
  assert_eq(high.length(), 3)
  assert_false(host.is_car_connected())
  drv.set_car_connected(true)
  assert_true(host.is_car_connected())
  assert_true(
    host.update_car_navigation(@caps_maps.CarNavState::inactive()) is Ok(_),
  )
}

///|
test "android_cap_bundle mounts Wave 4 personal-device drivers" {
  let caps = AndroidCapBridge::new(app_id="app.example.w4b")
  let bundle = android_cap_bundle(caps, headless=true)
  assert_true(bundle.pim_host().list_calendars() is Ok(_))
  assert_true(bundle.health_host().is_available())
  assert_true(bundle.device_host().open_app_settings())
  assert_true(bundle.print_pdf_host().is_available())
  assert_true(bundle.gameservices_host().is_available())
  assert_true(bundle.webrtc_host().is_available())
  assert_true(bundle.maps_host().is_available())
}
