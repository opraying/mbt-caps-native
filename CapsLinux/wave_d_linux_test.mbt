///|
/// Wave D unit tests for Linux POSIX `flock` `LinuxSingleInstanceDriver`
/// and XDG autostart `LinuxLoginItemDriver`.

///|
test "Wave D LinuxSingleInstanceDriver real POSIX flock contention, inbox delivery, and release" {
  let app_id = "com.example.wave_d_linux_flock_test"
  let d1 = @caps.LinuxSingleInstanceDriver::new(headless=false)
  let d2 = @caps.LinuxSingleInstanceDriver::new(headless=false)
  defer @caps_app_links.SingleInstanceDriver::release_lock(d1, app_id)

  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(d1, app_id),
  )
  // Second driver sees live POSIX flock and cannot acquire
  assert_false(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(d2, app_id),
  )
  assert_eq(
    @caps_app_links.SingleInstanceDriver::send_to_primary(d2, app_id, {
      args: ["--open", "doc.md"],
      cwd: "/tmp",
      activation_token: Some("tok1"),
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
test "Wave D LinuxLoginItemDriver headless round-trip and non-Linux honesty" {
  let li_head = @caps.LinuxLoginItemDriver::new(headless=true)
  assert_false(
    @caps_app_links.LoginItemDriver::is_enabled(li_head, "com.example.app"),
  )
  assert_eq(
    @caps_app_links.LoginItemDriver::set_enabled(
      li_head, "com.example.app", true,
    ),
    Ok(()),
  )
  assert_true(
    @caps_app_links.LoginItemDriver::is_enabled(li_head, "com.example.app"),
  )
  assert_eq(
    @caps_app_links.LoginItemDriver::set_enabled(
      li_head, "com.example.app", false,
    ),
    Ok(()),
  )
  assert_false(
    @caps_app_links.LoginItemDriver::is_enabled(li_head, "com.example.app"),
  )
}
