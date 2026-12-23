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
test "macOS secondary windows without a place do not cover each other" {
  let manager = MacosWindowManager::new(headless=true)
  let open = id => {
    ignore(
      @caps_window.WindowManagerDriver::open_window(
        manager,
        @caps_window.SecondaryWindowSpec::new(id),
      ),
    )
    let win = manager.windows.get(id).unwrap()
    assert_true(win.tabbing_mode() == @AppKit.NSWindowTabbingMode::disallowed())
    win.frame().origin
  }
  let a = open("a")
  let b = open("b")
  let c = open("c")
  assert_eq((b.x - a.x, b.y - a.y), (24.0, -24.0))
  assert_eq((c.x - a.x, c.y - a.y), (48.0, -48.0))
  @caps_window.WindowManagerDriver::close_all_secondary(manager)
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

///|
test "a menu set again has only its new entries, and they wake the app" {
  let woken = Ref(0)
  let driver = MacosMenuDriver::new(headless=true, wake=() => woken.val += 1)
  let chosen : Array[String] = []
  let set = fn(id : String) {
    @caps_menu.MenuDriver::set_dock_menu(
      driver,
      @caps_menu.MenuSpec::new("dock", [
        @caps_menu.MenuItemSpec::new(id, "Entry"),
        @caps_menu.MenuItemSpec::new("more", "More", kind=Submenu, submenu=[
          @caps_menu.MenuItemSpec::new(id + "-inner", "Inner"),
        ]),
      ]),
      id => chosen.push(id),
    )
  }
  assert_eq(set("one"), Ok(()))
  assert_eq(set("two"), Ok(()))
  assert_eq(driver.subs.get("dock").unwrap().length(), 2)
  let menu = driver.menus.get("dock").unwrap()
  menu.perform_action_for_item_at_index(0L)
  menu
  .item_at_index(1L)
  .unwrap()
  .submenu()
  .unwrap()
  .perform_action_for_item_at_index(0L)
  assert_eq(chosen, ["two", "two-inner"])
  assert_eq(woken.val, 2)
}
