///|
/// Pure-MoonBit Windows multi-display (`Winuser::enum_display_monitors`),
/// secondary `HWND` (`WindowManager` + `Dwmapi` Mica/dark chrome),
/// System Tray (`Shellapi::TrayIcon` + popup `HMENU`), and Global Hotkeys
/// (`Winuser::RegisterHotKey` + `WM_HOTKEY` decode).

///|
#cfg(platform="windows")
fn win_desktop_supported() -> Bool {
  true
}

///|
#cfg(not(platform="windows"))
fn win_desktop_supported() -> Bool {
  false
}

///|
fn win_rect_to_display(r : @Win32Runtime.Rect) -> @caps_window.DisplayRect {
  let w = r.width().to_double()
  let h = r.height().to_double()
  {
    x: r.left.to_double(),
    y: r.top.to_double(),
    width: if w > 0.0 {
      w
    } else {
      1.0
    },
    height: if h > 0.0 {
      h
    } else {
      1.0
    },
  }
}

///|
fn apply_win_secondary_chrome(
  hwnd : UInt64,
  spec : @caps_window.SecondaryWindowSpec,
) -> Unit {
  if !win_desktop_supported() || hwnd == 0UL {
    return
  }
  ignore(@Dwmapi.set_immersive_dark_mode(hwnd, true))
  let wants_mica = spec.window_material == Some("mica") ||
    spec.window_chrome == Some("mica") ||
    spec.window_chrome.map(fn(s) { s.has_prefix("glass") }).unwrap_or(false)
  if wants_mica {
    ignore(@Dwmapi.set_system_backdrop(hwnd, 2))
    ignore(@Dwmapi.extend_frame_into_client_area_margins(hwnd, -1, -1, -1, -1))
  } else if spec.window_material == Some("acrylic") {
    ignore(@Dwmapi.set_system_backdrop(hwnd, 3))
    ignore(@Dwmapi.extend_frame_into_client_area_margins(hwnd, -1, -1, -1, -1))
  }
}
