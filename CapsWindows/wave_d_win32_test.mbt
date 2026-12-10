///|
/// Wave D unit tests for Windows `parse_win32_system_power_status`,
/// `WindowsSingleInstanceDriver`, `WindowsLoginItemDriver`, and `WindowsRecentDocsDriver`.

///|
test "Wave D parse_win32_system_power_status decodes AC, charging, Battery Saver, and desktop" {
  // 12-byte SYSTEM_POWER_STATUS:
  // [0]=ACLineStatus, [1]=BatteryFlag, [2]=BatteryLifePercent, [3]=SystemStatusFlag,
  // [4..7]=BatteryLifeTime, [8..11]=BatteryFullLifeTime
  let charging_saver = Bytes::from_array([
    b'\x01', // AC online
     b'\x08', // BatteryFlag: charging
     b'\x52', // 82%
     b'\x01', // SystemStatusFlag: Battery Saver on
     b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF',
  ])
  let st1 = @caps.parse_win32_system_power_status(charging_saver)
  assert_eq(st1.charging, true)
  assert_eq(st1.level, 0.82)
  assert_eq(st1.low_power_mode, true)

  // Desktop without battery (BatteryFlag=0x80, BatteryLifePercent=0xFF)
  let desktop = Bytes::from_array([
    b'\x01', b'\x80', b'\xFF', b'\x00', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF',
    b'\xFF', b'\xFF', b'\xFF',
  ])
  let st2 = @caps.parse_win32_system_power_status(desktop)
  assert_eq(st2.charging, true)
  assert_eq(st2.level, 1.0)
  assert_eq(st2.low_power_mode, false)

  // Battery discharging at 35%, saver off
  let discharging = Bytes::from_array([
    b'\x00', b'\x01', b'\x23', b'\x00', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF',
    b'\xFF', b'\xFF', b'\xFF',
  ])
  let st3 = @caps.parse_win32_system_power_status(discharging)
  assert_eq(st3.charging, false)
  assert_eq(st3.level, 0.35)
  assert_eq(st3.low_power_mode, false)
}

///|
test "Wave D WindowsSingleInstanceDriver, WindowsLoginItemDriver, and WindowsRecentDocsDriver" {
  let si_head = @caps.WindowsSingleInstanceDriver::new(headless=true)
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si_head, "app.win"),
  )
  assert_false(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si_head, "app.win"),
  )
  @caps_app_links.SingleInstanceDriver::release_lock(si_head, "app.win")
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si_head, "app.win"),
  )

  let li_head = @caps.WindowsLoginItemDriver::new(headless=true)
  assert_eq(
    @caps_app_links.LoginItemDriver::set_enabled(li_head, "app.win", true),
    Ok(()),
  )
  assert_true(@caps_app_links.LoginItemDriver::is_enabled(li_head, "app.win"))

  // Non-headless off-Windows host fails honestly
  let li_live = @caps.WindowsLoginItemDriver::new(headless=false)
  assert_false(@caps_app_links.LoginItemDriver::is_enabled(li_live, "app.win"))
  assert_true(
    @caps_app_links.LoginItemDriver::set_enabled(li_live, "app.win", true)
    is Err(_),
  )

  let rd = @caps.WindowsRecentDocsDriver::new(headless=true)
  let rd_host = @caps_desktop_io.RecentDocsHost::new(rd)
  assert_true(
    rd_host.add_recent(
      @caps_desktop_io.RecentDocumentEntry::new(
        "C:\\Users\\demo\\report.pdf",
        display_name="Report",
      ),
    ),
  )
  assert_eq(rd_host.list_recent(10).length(), 1)
  assert_true(rd_host.clear_recent())
  assert_eq(rd_host.list_recent(10).length(), 0)
}
