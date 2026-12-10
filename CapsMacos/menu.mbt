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
  subs : Array[@Objc2Runtime.Subscription]
}

///|
pub fn MacosMenuDriver::new(
  headless~ : Bool = false,
  window_fn~ : () -> @AppKit.NSWindow? = fn() { None },
) -> MacosMenuDriver {
  { headless, window_fn, menus: Map([]), subs: [], }
}

///|
fn MacosMenuDriver::build_nsmenu(
  self : MacosMenuDriver,
  spec : @caps_menu.MenuSpec,
  on_click : (String) -> Unit,
) -> @AppKit.NSMenu {
  let menu = @AppKit.NSMenu::new_popup(title=spec.id)
  fn populate(
    target : @AppKit.NSMenu,
    items : Array[@caps_menu.MenuItemSpec],
  ) -> Unit {
    for item in items {
      match item.kind {
        Separator => target.add_separator()
        Submenu => {
          let sub_menu = @AppKit.NSMenu::new_popup(title=item.label)
          populate(sub_menu, item.submenu)
          let parent_item = @AppKit.NSMenuItem::alloc().init_with_title(
            item.label,
            action=None,
            key_equivalent="",
          )
          parent_item.set_enabled(item.enabled)
          parent_item.set_submenu(Some(sub_menu))
          target.add_item(parent_item)
        }
        Checkbox | Radio | Normal => {
          let iid = item.id
          let sub = target.add_action_item(
            item.label,
            fn(_mi) { on_click(iid) },
            enabled=item.enabled,
            key_equivalent=item.accelerator.unwrap_or(""),
            checked=item.checked,
          )
          self.subs.push(sub)
        }
      }
    }
  }
  populate(menu, spec.items)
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
  let menu = self.build_nsmenu(spec, on_click)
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
  let menu = self.build_nsmenu(spec, on_click)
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
  let menu = self.build_nsmenu(spec, on_click)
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
  let menu = self.build_nsmenu(spec, on_click)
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
