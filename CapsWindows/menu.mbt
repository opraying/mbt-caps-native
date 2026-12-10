///|
/// Platform implementation of `opraying/caps/Menu` (WindowsMenuDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Windows popup & window menu driver using `@Winuser.Window::popup_menu_tree`.
pub struct WindowsMenuDriver {
  headless : Bool
  window_provider : () -> @Winuser.Window?
  menus : Map[String, @caps_menu.MenuSpec]
}

///|
pub fn WindowsMenuDriver::new(
  headless~ : Bool = false,
  window_provider~ : () -> @Winuser.Window? = fn() { None },
) -> WindowsMenuDriver {
  { headless, window_provider, menus: Map([]), }
}

///|
pub impl @caps_menu.MenuDriver for WindowsMenuDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_menu.MenuDriver for WindowsMenuDriver with fn set_app_menu(
  self,
  spec,
  _on_click,
) {
  self.menus.set("app", spec)
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for WindowsMenuDriver with fn set_dock_menu(
  self,
  spec,
  _on_click,
) {
  self.menus.set("dock", spec)
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for WindowsMenuDriver with fn set_window_menu(
  self,
  window_id,
  spec,
  _on_click,
) {
  self.menus.set("win:" + window_id, spec)
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for WindowsMenuDriver with fn popup_context_menu(
  self,
  _window_id,
  x,
  y,
  spec,
  on_click,
) {
  if self.headless {
    return Ok(())
  }
  match (self.window_provider)() {
    Some(win) =>
      try {
        match
          win.popup_menu_tree(
            to_winuser_menu_items(spec.items),
            x.to_int(),
            y.to_int(),
          ) {
          Some(id) => on_click(id)
          None => ()
        }
        Ok(())
      } catch {
        err => Err("popup_menu_tree failed: \{err}")
      }
    None => Ok(())
  }
}

///|
/// Windows clipboard driver using `@Winuser.clipboard_*`.
