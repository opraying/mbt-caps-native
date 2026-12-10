///|
/// Platform implementation of `opraying/caps` (dialog) (LinuxDialogDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxDialogDriver {
  headless : Bool
  parent_provider : () -> @Gtk.Window?
}

///|
pub fn LinuxDialogDriver::new(
  headless~ : Bool = false,
  parent_provider~ : () -> @Gtk.Window? = fn() { None },
) -> LinuxDialogDriver {
  { headless, parent_provider, }
}

///|
/// Build a GTK4 `@Gtk.FileDialog` configured from declarative dialog fields.
pub fn build_gtk_file_dialog(
  title : String,
  accept_label~ : String? = None,
  initial_name~ : String? = None,
) -> @Gtk.FileDialog {
  let dlg = @Gtk.FileDialog::new()
  dlg.set_modal(true)
  if title != "" {
    dlg.set_title(title)
  }
  match accept_label {
    Some(lbl) if lbl != "" => dlg.set_accept_label(Some(lbl))
    _ => ()
  }
  match initial_name {
    Some(name) if name != "" => dlg.set_initial_name(Some(name))
    _ => ()
  }
  dlg
}

///|
pub extend LinuxDialogDriver with @caps_desktop_io.DialogDriver::{show_dialog}

///|
fn linux_build_file_filters(
  filters : Array[@caps_desktop_io.FileFilter],
) -> @Gio.ListStore? {
  if filters.length() == 0 {
    return None
  }
  let store = @Gio.ListStore::new(@Gtk.FileFilter::static_gtype())
  for f in filters {
    let gf = @Gtk.FileFilter::new()
    if f.name != "" {
      gf.set_name(Some(f.name))
    }
    for ext in f.extensions {
      if ext != "" && ext != "*" {
        gf.add_suffix(ext)
      }
    }
    store.append(gf)
  }
  Some(store)
}

///|
pub impl @caps_desktop_io.DialogDriver for LinuxDialogDriver with fn show_dialog(
  self,
  spec,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => return @caps_desktop_io.decode_dialog_result(raw)
    _ => ()
  }
  if self.headless || @Gdk.Display::get_default() is None {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let parent : &@Gtk.IsWindow? = match (self.parent_provider)() {
    Some(w) => Some(w)
    None => None
  }
  let result : Ref[@caps_desktop_io.DialogResult] = {
    val: @caps_desktop_io.DialogResult::Cancelled,
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(s) => {
      let dlg = build_gtk_file_dialog(s.title, accept_label=s.button_label)
      match linux_build_file_filters(s.filters) {
        Some(store) => dlg.set_filters(Some(store))
        None => ()
      }
      match s.default_path {
        Some(dp) if dp != "" =>
          dlg.set_initial_folder(Some(@Gio.File::new_for_path(dp)))
        _ => ()
      }
      @LinuxRuntime.run_async_with_glib(async fn() {
        try {
          if s.can_choose_directories && !s.can_choose_files {
            let folder = dlg.select_folder_async(parent)
            match folder.path() {
              Some(p) if p != "" =>
                result.val = @caps_desktop_io.DialogResult::Paths([p])
              _ => ()
            }
          } else {
            match dlg.open_file_opt_async(parent) {
              Some(file) =>
                match file.path() {
                  Some(p) if p != "" =>
                    result.val = @caps_desktop_io.DialogResult::Paths([p])
                  _ => ()
                }
              None => ()
            }
          }
        } catch {
          _ => result.val = @caps_desktop_io.DialogResult::Cancelled
        }
      })
      result.val
    }
    @caps_desktop_io.DialogSpec::SaveFile(s) => {
      let dlg = build_gtk_file_dialog(
        s.title,
        accept_label=s.button_label,
        initial_name=s.default_name,
      )
      match linux_build_file_filters(s.filters) {
        Some(store) => dlg.set_filters(Some(store))
        None => ()
      }
      match s.default_path {
        Some(dp) if dp != "" =>
          dlg.set_initial_folder(Some(@Gio.File::new_for_path(dp)))
        _ => ()
      }
      @LinuxRuntime.run_async_with_glib(async fn() {
        try {
          match dlg.save_file_opt_async(parent) {
            Some(file) =>
              result.val = @caps_desktop_io.DialogResult::SavedPath(file.path())
            None => ()
          }
        } catch {
          _ => result.val = @caps_desktop_io.DialogResult::Cancelled
        }
      })
      result.val
    }
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let heading = if m.title != "" { m.title } else { m.message }
      let body = if m.title != "" { m.message } else { m.detail.unwrap_or("") }
      let adw_dlg = @Adw.AlertDialog::new(Some(heading), body~)
      let btns = if m.buttons.length() > 0 { m.buttons } else { ["OK"] }
      for i, label in btns {
        adw_dlg.add_response("\{i}", label)
      }
      if m.default_id >= 0 && m.default_id < btns.length() {
        adw_dlg.set_default_response(Some("\{m.default_id}"))
      }
      if m.cancel_id >= 0 && m.cancel_id < btns.length() {
        adw_dlg.set_close_response("\{m.cancel_id}")
      }
      let parent_widget : &@Gtk.IsWidget? = match (self.parent_provider)() {
        Some(w) => Some(w.as_gtk_widget())
        None => None
      }
      @LinuxRuntime.run_async_with_glib(async fn() {
        try {
          let chosen_id = adw_dlg.choose_async(parent_widget)
          let mut idx = 0
          let mut valid = chosen_id.length() > 0
          for ch in chosen_id {
            if ch >= '0' && ch <= '9' {
              idx = idx * 10 + (ch.to_int() - '0'.to_int())
            } else {
              valid = false
              break
            }
          }
          if valid && idx >= 0 {
            result.val = @caps_desktop_io.DialogResult::ButtonIndex(idx)
          }
        } catch {
          _ => result.val = @caps_desktop_io.DialogResult::Cancelled
        }
      })
      result.val
    }
  }
}

///|
/// Native Linux Shell operations (`reveal_path`, `move_to_trash`, `open_with_default`)
/// using Gio (`g_file_trash`, `g_app_info_launch_default_for_uri`).
