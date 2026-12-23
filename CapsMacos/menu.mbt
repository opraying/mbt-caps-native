///|
/// Platform implementation of `opraying/caps/Menu` (MacosMenuDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// macOS Cocoa / LocalAuthentication / AVFoundation / Foundation / AppKit
/// OS drivers for `caps/{menu,clipboard,biometrics,camera,haptics,share,process,netproxy,discovery,permissions,app_links}`.

///|
/// macOS `NSMenu` driver for app menu bar, dock menu, window menu, and popup context menus.
pub struct MacosMenuDriver {
  headless : Bool
  window_fn : () -> @AppKit.NSWindow?
  menus : Map[String, @AppKit.NSMenu]
  /// What keeps the entries of each menu working.
  subs : Map[String, Array[@Objc2Runtime.Subscription]]
  wake : () -> Unit
}

///|
pub fn MacosMenuDriver::new(
  headless~ : Bool = false,
  window_fn~ : () -> @AppKit.NSWindow? = fn() { None },
  wake~ : () -> Unit = fn() { () },
) -> MacosMenuDriver {
  { headless, window_fn, menus: Map([]), subs: Map([]), wake, }
}

///|
fn MacosMenuDriver::build_nsmenu(
  self : MacosMenuDriver,
  slot : String,
  spec : @caps_menu.MenuSpec,
  on_click : (String) -> Unit,
) -> @AppKit.NSMenu {
  let menu = @AppKit.NSMenu::new_popup(title=spec.id)
  let subs : Array[@Objc2Runtime.Subscription] = []
  fn populate(
    target : @AppKit.NSMenu,
    items : Array[@caps_menu.MenuItemSpec],
  ) -> Unit {
    for item in items {
      match item.kind {
        Separator => target.add_separator()
        Submenu =>
          populate(
            macos_add_submenu(target, item.label, enabled=item.enabled),
            item.submenu,
          )
        Checkbox | Radio | Normal => {
          let iid = item.id
          let sub = macos_add_menu_item(
            target,
            item.label,
            fn() {
              on_click(iid)
              (self.wake)()
            },
            accelerator=item.accelerator,
            enabled=item.enabled,
            checked=item.checked,
          )
          subs.push(sub)
        }
      }
    }
  }
  populate(menu, spec.items)
  // The menu that was here before is gone, and its entries with it.
  for old in self.subs.get(slot).unwrap_or([]) {
    old.cancel()
  }
  self.subs.set(slot, subs)
  menu
}

///|
pub impl @caps_menu.MenuDriver for MacosMenuDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_menu.MenuDriver for MacosMenuDriver with fn set_app_menu(
  self,
  spec,
  on_click,
) {
  let menu = self.build_nsmenu("app", spec, on_click)
  self.menus.set("app", menu)
  if !self.headless {
    @AppKit.NSApplication::shared_application().set_main_menu(Some(menu))
  }
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for MacosMenuDriver with fn set_dock_menu(
  self,
  spec,
  on_click,
) {
  let menu = self.build_nsmenu("dock", spec, on_click)
  if !self.headless &&
    !@AppKit.NSApplication::shared_application().set_dock_menu(
      if spec.items.is_empty() {
        None
      } else {
        Some(menu)
      },
    ) {
    return Err("the application has a dock menu of its own")
  }
  self.menus.set("dock", menu)
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for MacosMenuDriver with fn set_window_menu(
  self,
  window_id,
  spec,
  on_click,
) {
  let menu = self.build_nsmenu("win:" + window_id, spec, on_click)
  self.menus.set("win:" + window_id, menu)
  if !self.headless {
    @AppKit.NSApplication::shared_application().set_windows_menu(Some(menu))
  }
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for MacosMenuDriver with fn popup_context_menu(
  self,
  _window_id,
  x,
  y,
  spec,
  on_click,
) {
  let menu = self.build_nsmenu("context", spec, on_click)
  if !self.headless {
    match (self.window_fn)() {
      Some(win) =>
        match win.content_view() {
          Some(view) => ignore(menu.popup_in_view(view, x, y))
          None => ()
        }
      None => ()
    }
  }
  Ok(())
}

///|
/// Rich macOS clipboard over `NSPasteboard::general_pasteboard()`.
