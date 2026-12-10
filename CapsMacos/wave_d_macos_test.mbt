///|
/// Wave D unit tests for macOS `MacosSingleInstanceDriver`, `MacosLoginItemDriver`,
/// and shared `@apple_common` Discovery / PIM / Sensors delegation.

///|
test "Wave D MacosSingleInstanceDriver real lockfile contention, inbox delivery, and release" {
  let app_id = "com.example.wave_d_macos_lock_test"
  let d1 = @caps.MacosSingleInstanceDriver::new(headless=false)
  let d2 = @caps.MacosSingleInstanceDriver::new(headless=false)
  @caps_app_links.SingleInstanceDriver::release_lock(d1, app_id)
  defer @caps_app_links.SingleInstanceDriver::release_lock(d1, app_id)

  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(d1, app_id),
  )
  assert_false(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(d2, app_id),
  )
  assert_eq(
    @caps_app_links.SingleInstanceDriver::send_to_primary(d2, app_id, {
      args: ["app://open/doc/42"],
      cwd: "/tmp",
      activation_token: None,
    }),
    Ok(()),
  )
  @caps_app_links.SingleInstanceDriver::release_lock(d1, app_id)
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(d2, app_id),
  )
  @caps_app_links.SingleInstanceDriver::release_lock(d2, app_id)
}

///|
test "Wave D MacosLoginItemDriver headless round-trip and unbundled honesty" {
  let li_head = @caps.MacosLoginItemDriver::new(headless=true)
  assert_false(
    @caps_app_links.LoginItemDriver::is_enabled(li_head, "com.example.demo"),
  )
  assert_eq(
    @caps_app_links.LoginItemDriver::set_enabled(
      li_head, "com.example.demo", true,
    ),
    Ok(()),
  )
  assert_true(
    @caps_app_links.LoginItemDriver::is_enabled(li_head, "com.example.demo"),
  )

  let li_live = @caps.MacosLoginItemDriver::new(headless=false)
  assert_false(
    @caps_app_links.LoginItemDriver::is_enabled(li_live, "com.example.demo"),
  )
  assert_true(
    @caps_app_links.LoginItemDriver::set_enabled(
      li_live, "com.example.demo", true,
    )
    is Err(_),
  )
}

///|
test "Wave D macOS shared apple-common Discovery, PIM, and Sensors delegation" {
  let disc = @caps.MacosDiscoveryDriver::new(headless=true)
  let d_host = @caps_discovery.DiscoveryHost::new(disc)
  let rec = @caps_discovery.ServiceRecord::new("MacHost", "_app._tcp", 9090)
  match d_host.publish(rec) {
    Ok(id) => assert_true(d_host.unpublish(id))
    Err(e) => fail("MacosDiscoveryDriver publish failed: \{e}")
  }

  let sens = @caps.MacosSensorDriver::new(headless=true)
  assert_true(
    @caps_sensors.SensorDriver::availability(
      sens,
      @caps_sensors.SensorKind::Gyroscope,
    ).supported,
  )
}
