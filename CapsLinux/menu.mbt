///|
/// Platform implementation of `opraying/caps/Menu` (LinuxMenuDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Linux GTK4 / GDK4 / Gio / Portal OS capability drivers for
/// `caps/{menu,clipboard,biometrics,camera,share,process,netproxy,discovery,permissions}`.

///|
/// Linux `@Gio.Menu` + `@Gtk.PopoverMenu` menu driver.
pub struct LinuxMenuDriver {
  headless : Bool
  parent_provider : () -> @Gtk.Window?
  menus : Map[String, @Gio.Menu]
}

///|
pub fn LinuxMenuDriver::new(
  headless~ : Bool = false,
  parent_provider~ : () -> @Gtk.Window? = fn() { None },
) -> LinuxMenuDriver {
  { headless, parent_provider, menus: Map([]), }
}

///|
fn build_gio_menu(spec : @caps_menu.MenuSpec) -> @Gio.Menu {
  let root = @Gio.Menu::new()
  fn fill(target : @Gio.Menu, items : Array[@caps_menu.MenuItemSpec]) -> Unit {
    for item in items {
      match item.kind {
        Separator => {
          let sec = @Gio.Menu::new()
          target.append_section(None, sec)
        }
        Submenu => {
          let sub = @Gio.Menu::new()
          fill(sub, item.submenu)
          target.append_submenu(Some(item.label), sub)
        }
        Checkbox | Radio | Normal =>
          target.append(Some(item.label), detailed_action="app." + item.id)
      }
    }
  }
  fill(root, spec.items)
  root
}

///|
pub impl @caps_menu.MenuDriver for LinuxMenuDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_menu.MenuDriver for LinuxMenuDriver with fn set_app_menu(
  self,
  spec,
  _on_click,
) {
  self.menus.set("app", build_gio_menu(spec))
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for LinuxMenuDriver with fn set_dock_menu(
  self,
  spec,
  _on_click,
) {
  self.menus.set("dock", build_gio_menu(spec))
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for LinuxMenuDriver with fn set_window_menu(
  self,
  window_id,
  spec,
  _on_click,
) {
  self.menus.set("win:" + window_id, build_gio_menu(spec))
  Ok(())
}

///|
pub impl @caps_menu.MenuDriver for LinuxMenuDriver with fn popup_context_menu(
  self,
  _window_id,
  x,
  y,
  spec,
  _on_click,
) {
  if self.headless || @Gdk.Display::get_default() is None {
    return Ok(())
  }
  let menu = build_gio_menu(spec)
  let pop = @Gtk.PopoverMenu::new_from_model(Some(menu.as_gio_menu_model()))
  match (self.parent_provider)() {
    Some(w) => {
      pop.set_parent(w.as_gtk_widget())
      pop.set_pointing_to(
        Some(@Gdk.Rectangle::new(x=x.to_int(), y=y.to_int(), width=1, height=1)),
      )
      pop.popup()
    }
    None => ()
  }
  Ok(())
}

///|
/// Linux clipboard wrapping `LinuxCapBridge` (`Gdk.Clipboard` + headless fallback).
