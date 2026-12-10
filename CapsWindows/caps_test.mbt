///|
test "WindowsSqliteDriver runs SQLite queries over Winsqlite" {
  let drv : &@caps_db.SqliteDriver = @caps.WindowsSqliteDriver::new()
  let host = @caps_db.DbSessionHost::new(drv)
  let h = host.open(":memory:")
  assert_true(h > 0)
  assert_eq(host.exec(h, "CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT);"), 0)
  assert_eq(host.exec(h, "INSERT INTO t VALUES (1, 'winsqlite-ok');"), 0)
  let q = host.query_with_blobs(h, "SELECT v FROM t WHERE id = ?", "[1]", b"")
  assert_true(q.contains("winsqlite-ok"))
  host.close_all()
}

///|
test "Win32 desktop caps adapters (displays, menu projection, off-Windows graceful fallback)" {
  let wm = @caps.WindowsWindowManager::new(
    fallback_width=1280.0,
    fallback_height=720.0,
    fallback_scale=1.5,
  )
  let displays = @caps_window.WindowManagerDriver::list_displays(wm)
  let tdrv = @caps.WindowsTrayDriver::new()
  if @caps_tray.TrayDriver::is_supported(tdrv) {
    assert_true(displays.length() >= 1 && displays[0].scale_factor > 0.0)
  } else {
    assert_eq(displays.length(), 1)
    assert_eq(displays[0].scale_factor, 1.5)
  }

  let (witems, id_map) = @caps.to_win32_tray_menu_items([
    @caps_tray.TrayMenuItem::normal("open", "Open"),
    @caps_tray.TrayMenuItem::separator(),
    @caps_tray.TrayMenuItem::submenu("sub", "Tools", [
      @caps_tray.TrayMenuItem::checkbox("opt", "Enabled", checked=true),
    ]),
  ])
  assert_eq(witems.length(), 3)
  assert_eq(id_map.get(1U), Some("open"))
  assert_eq(id_map.get(2U), Some("opt"))

  let hdrv = @caps.WindowsHotkeyDriver::new()
  let ev = @Winuser.decode_wm_hotkey(1UL, 0x004B_0006UL)
  assert_eq(ev.id, 1)
  assert_eq(ev.virtual_key, 0x4BU)
  assert_eq(hdrv.dispatch_wm_hotkey(1UL, 0x004B_0006UL), false)
  @caps_tray.TrayDriver::destroy_all(tdrv)
  @caps_hotkeys.HotkeyDriver::unregister_all(hdrv)
}

///|
test "Slice AE Windows BCrypt/Dialog/Notification drivers" {
  let sess = @caps_crypto.CryptoSession::new(
    @caps.WindowsCryptoDriver::new(headless=true),
  )
  let b1 = sess.get_random_values(32)
  let b2 = sess.get_random_values(32)
  assert_eq(b1.length(), 32)
  assert_true(b1 != b2)
  assert_eq(sess.random_uuid().length(), 36)

  let dlg = @caps_desktop_io.DialogHost::new(
    @caps.WindowsDialogDriver::new(headless=true),
  )
  assert_eq(
    dlg.open_file({
      title: "Open",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    None,
  )

  let notif = @caps_desktop_io.NotificationHost::new(
    @caps.WindowsNotificationDriver::new(),
  )
  notif.show({
    id: "win-n1",
    title: "Hello",
    body: "Win32",
    subtitle: None,
    silent: false,
    actions: [],
  })
  assert_eq(notif.active_count(), 1)
  notif.close_all()
  assert_eq(notif.active_count(), 0)
}

///|
test "Slice AM Windows Win32CapBridge io_* and desktop manager/tray/hotkey bridges" {
  let caps = @caps.Win32CapBridge::new(headless=true)
  assert_eq(caps.io_open("http", "https://example.com", ""), -1)
  assert_eq(caps.io_open("ws", "", ""), -1)
  assert_eq(caps.io_poll(), None)
  caps.io_consume(1)
  assert_eq(caps.io_bytes(1), None)
  assert_false(caps.has_pending_io())

  let wm = @caps.WindowsWindowManager::new(
    fallback_width=1024.0,
    fallback_height=768.0,
    fallback_scale=1.5,
  )
  assert_true(@caps_window.WindowManagerDriver::list_displays(wm).length() >= 1)

  let tray = @caps.WindowsTrayDriver::new()
  assert_false(tray.dispatch_tray_message(0UL, 0UL))
  let hk = @caps.WindowsHotkeyDriver::new()
  assert_false(hk.dispatch_wm_hotkey(0UL, 0UL))

  let rects : Array[@caps_window.DisplayRect] = [
    { x: 10.0, y: 10.0, width: 100.0, height: 40.0, },
  ]
  assert_eq(
    @caps.win32_titleband_hit_test(
      5.0,
      5.0,
      @caps_window.WindowPointerEvents::Painted,
      rects,
    ),
    @caps.HTTRANSPARENT,
  )
  assert_eq(
    @caps.win32_titleband_hit_test(
      20.0,
      20.0,
      @caps_window.WindowPointerEvents::Painted,
      rects,
      titlebar_height=32.0,
      max_button_rect=Some({ x: 15.0, y: 15.0, width: 20.0, height: 20.0, }),
    ),
    @caps.HTMAXBUTTON,
  )
  assert_eq(
    @caps.win32_titleband_hit_test(
      50.0,
      20.0,
      @caps_window.WindowPointerEvents::Auto,
      rects,
      titlebar_height=32.0,
    ),
    @caps.HTCAPTION,
  )
}
