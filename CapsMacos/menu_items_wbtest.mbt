///|
test "menu accelerators become AppKit key equivalents" {
  let command = @AppKit.NSEventModifierFlags::command()
  let shift = @AppKit.NSEventModifierFlags::shift()
  assert_eq(macos_key_equivalent("CmdOrCtrl+O"), ("o", command))
  assert_eq(macos_key_equivalent("CmdOrCtrl+Shift+Z"), ("z", command | shift))
  assert_eq(macos_key_equivalent("CmdOrCtrl+,"), (",", command))
  assert_eq(macos_key_equivalent("q"), ("q", command))
  assert_eq(macos_key_equivalent("").0, "")
  assert_eq(macos_key_equivalent("CmdOrCtrl+").0, "")
}

///|
test "a tray submenu is a menu of its own, and its items report their ids" {
  let menu = @AppKit.NSMenu::new_popup()
  let subs : Array[@Objc2Runtime.Subscription] = []
  macos_populate_tray_items(
    menu,
    [
      @caps_tray.TrayMenuItem::normal("open", "Open", enabled=false),
      @caps_tray.TrayMenuItem::separator(),
      @caps_tray.TrayMenuItem::submenu("theme", "Theme", [
        @caps_tray.TrayMenuItem::radio("light", "Light", group=1, checked=true),
        @caps_tray.TrayMenuItem::radio("dark", "Dark", group=1),
      ]),
    ],
    _ => (),
    subs,
  )
  assert_eq(menu.number_of_items(), 3L)
  let open = menu.item_at_index(0L).unwrap()
  assert_false(open.is_enabled())
  let theme = menu.item_at_index(2L).unwrap()
  assert_eq(theme.title(), "Theme")
  assert_eq(theme.submenu().unwrap().number_of_items(), 2L)
  assert_eq(subs.length(), 3)
}

///|
test "a macOS secondary window the user closes is forgotten and reported" {
  let manager = MacosWindowManager::new(headless=true)
  let closed : Array[String] = []
  let stop = @caps_window.WindowManagerDriver::on_window_closed(manager, id => {
    closed.push(id)
  })
  let open = id => {
    @caps_window.WindowManagerDriver::open_window(
      manager,
      @caps_window.SecondaryWindowSpec::new(id),
    )
  }
  assert_true(open("a") is Ok(_))
  assert_true(open("b") is Ok(_))
  // As the red button does.
  manager.windows.get("a").unwrap().close()
  assert_eq(closed, ["a"])
  assert_true(@caps_window.WindowManagerDriver::close_window(manager, "b"))
  assert_eq(closed, ["a"])
  assert_true(open("a") is Ok(_))
  @caps_window.WindowManagerDriver::close_all_secondary(manager)
  assert_eq(manager.secondary_count(), 0)
  stop()
}
