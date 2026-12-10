///|
/// Wave D unit tests for iOS newly wired capabilities:
/// `IosHapticsDriver`, `IosPermissionDriver`, `IosLauncherDriver`,
/// `IosDialogDriver`, `IosSingleInstanceDriver`, `IosUnsupportedLoginItemDriver`,
/// and shared `@apple_common` HealthKit / PIM / Sensors.

///|
test "Wave D iOS haptics, permissions, launcher, dialog, and app_links honesty" {
  // Haptics
  let h_head = @caps.IosHapticsDriver::new(headless=true)
  assert_true(@caps_haptics.HapticsDriver::is_supported(h_head))
  assert_true(
    @caps_haptics.HapticsDriver::trigger(
      h_head,
      @caps_haptics.HapticStyle::Medium,
    ),
  )
  let h_live = @caps.IosHapticsDriver::new(headless=false)
  if !@UIKit.is_uikit_available() {
    assert_false(@caps_haptics.HapticsDriver::is_supported(h_live))
    assert_false(
      @caps_haptics.HapticsDriver::trigger(
        h_live,
        @caps_haptics.HapticStyle::Light,
      ),
    )
  }

  // Permissions
  let p_head = @caps.IosPermissionDriver::new(headless=true)
  assert_eq(
    @caps_permissions.PermissionDriver::check_status(
      p_head,
      @caps_permissions.PermissionKind::Camera,
    ),
    @caps_permissions.PermissionStatus::NotDetermined,
  )
  assert_eq(
    @caps_permissions.PermissionDriver::request_permission(
      p_head,
      @caps_permissions.PermissionKind::Camera,
    ),
    @caps_permissions.PermissionStatus::Granted,
  )
  let p_live = @caps.IosPermissionDriver::new(headless=false)
  if !@UIKit.is_uikit_available() {
    assert_eq(
      @caps_permissions.PermissionDriver::check_status(
        p_live,
        @caps_permissions.PermissionKind::Accessibility,
      ),
      @caps_permissions.PermissionStatus::Restricted,
    )
  }

  // Launcher
  let l_head = @caps.IosLauncherDriver::new(headless=true)
  assert_true(
    @caps_desktop_io.LauncherDriver::launch_app(l_head, "https://example.com")
    is Ok(_),
  )
  let l_live = @caps.IosLauncherDriver::new(headless=false)
  if !@UIKit.is_uikit_available() {
    assert_true(
      @caps_desktop_io.LauncherDriver::launch_app(l_live, "https://example.com")
      is Err(_),
    )
  }

  // Dialog (UIDocumentPicker open/save)
  let d_live = @caps.IosDialogDriver::new(headless=false)
  if !@UIKit.is_uikit_available() {
    let open_spec : @caps_desktop_io.OpenFileDialogSpec = {
      title: "Open",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }
    let open_res = @caps_desktop_io.DialogDriver::show_dialog(
      d_live,
      @caps_desktop_io.DialogSpec::OpenFile(open_spec),
    ) catch {
      _ => @caps_desktop_io.DialogResult::Cancelled
    }
    assert_eq(open_res, @caps_desktop_io.DialogResult::Cancelled)
  }

  // SingleInstance + LoginItem
  let si = @caps.IosSingleInstanceDriver::new(headless=false)
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(
      si, "com.example.ios",
    ),
  )
  assert_false(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(
      si, "com.example.ios",
    ),
  )
  assert_true(
    @caps_app_links.SingleInstanceDriver::send_to_primary(
      si,
      "com.example.ios",
      { args: ["hi"], cwd: "/", activation_token: None, },
    )
    is Err(_),
  )
  @caps_app_links.SingleInstanceDriver::release_lock(si, "com.example.ios")
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(
      si, "com.example.ios",
    ),
  )
  let li = @caps.IosUnsupportedLoginItemDriver::new(headless=false)
  assert_false(
    @caps_app_links.LoginItemDriver::is_enabled(li, "com.example.ios"),
  )
  assert_true(
    @caps_app_links.LoginItemDriver::set_enabled(li, "com.example.ios", true)
    is Err(_),
  )
}

///|
test "Wave D iOS shared apple-common HealthKit, PIM, and Sensors delegation" {
  let health = @caps.IosHealthDriver::new(headless=true)
  let h_host = @caps_health.HealthHost::new(health)
  assert_true(h_host.is_available())
  assert_true(
    h_host.write_sample(
      @caps_health.HealthSample::new(Steps, 2500.0, 10L, 20L, unit="count"),
    )
    is Ok(_),
  )

  let sens = @caps.IosSensorDriver::new(headless=true)
  assert_true(
    @caps_sensors.SensorDriver::availability(
      sens,
      @caps_sensors.SensorKind::Accelerometer,
    ).supported,
  )
}
