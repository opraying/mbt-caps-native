///|
/// Platform implementation of `opraying/caps` (dialog) (WindowsDialogDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsDialogDriver {
  headless : Bool
  hwnd_provider : () -> UInt64
}

///|
pub fn WindowsDialogDriver::new(
  headless~ : Bool = false,
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
) -> WindowsDialogDriver {
  { headless, hwnd_provider, }
}

///|
pub extend WindowsDialogDriver with @caps_desktop_io.DialogDriver::{
  show_dialog,
  show_dialog_async,
}

///|
fn win_build_filters(
  filters : Array[@caps_desktop_io.FileFilter],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for f in filters {
    let patterns : Array[String] = []
    for ext in f.extensions {
      if ext == "*" {
        patterns.push("*.*")
      } else if ext != "" {
        patterns.push("*." + ext)
      }
    }
    if !patterns.is_empty() {
      let label = if f.name != "" { f.name } else { "Files" }
      out.push((label, patterns.join(";")))
    }
  }
  out
}

///|
fn win_run_file_dialog(
  is_save : Bool,
  hwnd : UInt64,
  title : String,
  default_path : String?,
  default_name : String?,
  multi_select : Bool,
  can_choose_directories : Bool,
  filters : Array[@caps_desktop_io.FileFilter],
) -> @caps_desktop_io.DialogResult {
  if !win_desktop_supported() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let title_opt : String? = if title != "" { Some(title) } else { None }
  let dir_opt : String? = match default_path {
    Some(dp) if dp != "" => Some(dp)
    _ => None
  }
  let name_opt : String? = match default_name {
    Some(n) if n != "" => Some(n)
    _ => None
  }
  let built_filters = win_build_filters(filters)
  try {
    if is_save {
      let saved = if built_filters.is_empty() {
        @Commdlg.save_file_dialog(
          hwnd~,
          title?=title_opt,
          default_dir?=dir_opt,
          default_name?=name_opt,
        )
      } else {
        @Commdlg.save_file_dialog(
          hwnd~,
          title?=title_opt,
          default_dir?=dir_opt,
          default_name?=name_opt,
          filters=built_filters[:],
        )
      }
      match saved {
        Some(chosen) if chosen != "" =>
          @caps_desktop_io.DialogResult::SavedPath(Some(chosen))
        _ => @caps_desktop_io.DialogResult::Cancelled
      }
    } else if can_choose_directories {
      @Combaseapi.co_init_sta() catch {
        _ => ()
      }
      let dlg = @Shobjidl_core.file_open_dialog_new()
      defer ignore(dlg.release())
      let cur_opts = dlg.options() catch { _ => 0U }
      let mut opts = cur_opts |
        @Shobjidl_core.FOS_PICKFOLDERS |
        @Shobjidl_core.FOS_FORCEFILESYSTEM
      if multi_select {
        opts = opts | @Shobjidl_core.FOS_ALLOWMULTISELECT
      }
      dlg.put_options(opts)
      match title_opt {
        Some(t) => dlg.put_title(t)
        None => ()
      }
      match dir_opt {
        Some(dp) =>
          try {
            let folder_item = @Shobjidl_core.shell_item_from_path(dp)
            defer ignore(folder_item.release())
            dlg.set_folder_checked(folder_item)
          } catch {
            _ => ()
          }
        None => ()
      }
      if multi_select {
        let paths = dlg.results_paths(hwnd_owner=hwnd)
        if paths.length() > 0 {
          @caps_desktop_io.DialogResult::Paths(paths)
        } else {
          @caps_desktop_io.DialogResult::Cancelled
        }
      } else {
        match dlg.result_path(hwnd_owner=hwnd) {
          Some(p) if p != "" => @caps_desktop_io.DialogResult::Paths([p])
          _ => @caps_desktop_io.DialogResult::Cancelled
        }
      }
    } else {
      let opened = if built_filters.is_empty() {
        @Commdlg.open_file_dialog(
          hwnd~,
          title?=title_opt,
          default_dir?=dir_opt,
          multi_select~,
        )
      } else {
        @Commdlg.open_file_dialog(
          hwnd~,
          title?=title_opt,
          default_dir?=dir_opt,
          filters=built_filters[:],
          multi_select~,
        )
      }
      match opened {
        Some(paths) if paths.length() > 0 =>
          @caps_desktop_io.DialogResult::Paths(paths)
        _ => @caps_desktop_io.DialogResult::Cancelled
      }
    }
  } catch {
    _ => @caps_desktop_io.DialogResult::Cancelled
  }
}

///|
pub impl @caps_desktop_io.DialogDriver for WindowsDialogDriver with fn show_dialog_async(
  self,
  spec,
  on_complete,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => {
      let res : Result[@caps_desktop_io.DialogResult, @caps_desktop_io.DesktopIoError] = Ok(
        @caps_desktop_io.decode_dialog_result(raw),
      ) catch {
        e => Err(e)
      }
      on_complete(res)
      return
    }
    _ => ()
  }
  match (spec, @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH")) {
    (@caps_desktop_io.DialogSpec::OpenFile(_), Some(p)) if p != "" => {
      on_complete(Ok(@caps_desktop_io.DialogResult::Paths([p])))
      return
    }
    (@caps_desktop_io.DialogSpec::SaveFile(_), Some(p)) if p != "" => {
      on_complete(Ok(@caps_desktop_io.DialogResult::SavedPath(Some(p))))
      return
    }
    _ => ()
  }
  if self.headless || !win_desktop_supported() {
    on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
    return
  }
  @Win32Runtime.dispatch_main(fn() {
    let res : Result[@caps_desktop_io.DialogResult, @caps_desktop_io.DesktopIoError] = Ok(
      self.show_dialog(spec),
    ) catch {
      e => Err(e)
    }
    on_complete(res)
  })
}

///|
pub impl @caps_desktop_io.DialogDriver for WindowsDialogDriver with fn show_dialog(
  self,
  spec,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => return @caps_desktop_io.decode_dialog_result(raw)
    _ => ()
  }
  match (spec, @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH")) {
    (@caps_desktop_io.DialogSpec::OpenFile(_), Some(p)) if p != "" =>
      return @caps_desktop_io.DialogResult::Paths([p])
    (@caps_desktop_io.DialogSpec::SaveFile(_), Some(p)) if p != "" =>
      return @caps_desktop_io.DialogResult::SavedPath(Some(p))
    _ => ()
  }
  if self.headless || !win_desktop_supported() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let hwnd = (self.hwnd_provider)()
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(s) =>
      win_run_file_dialog(
        false,
        hwnd,
        s.title,
        s.default_path,
        None,
        s.multi_select,
        s.can_choose_directories,
        s.filters,
      )
    @caps_desktop_io.DialogSpec::SaveFile(s) =>
      win_run_file_dialog(
        true,
        hwnd,
        s.title,
        s.default_path,
        s.default_name,
        false,
        false,
        s.filters,
      )
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let icon = match m.kind {
        @caps_desktop_io.MessageBoxKind::Info => @Winuser.MB_ICONINFORMATION
        @caps_desktop_io.MessageBoxKind::Warning => @Winuser.MB_ICONWARNING
        @caps_desktop_io.MessageBoxKind::Error => @Winuser.MB_ICONERROR
        @caps_desktop_io.MessageBoxKind::Question => @Winuser.MB_ICONQUESTION
      }
      let btn_style = if m.buttons.length() >= 3 {
        @Winuser.MB_YESNOCANCEL
      } else if m.buttons.length() > 1 {
        @Winuser.MB_YESNO
      } else {
        @Winuser.MB_OK
      }
      let body = match m.detail {
        Some(d) if d != "" => "\{m.message}\n\n\{d}"
        _ => m.message
      }
      try {
        let code = @Winuser.message_box(
          body,
          m.title,
          style=btn_style | icon,
          owner=hwnd,
        )
        // IDOK = 1, IDCANCEL = 2, IDYES = 6, IDNO = 7
        if code == 2 {
          if m.buttons.length() >= 3 {
            @caps_desktop_io.DialogResult::ButtonIndex(2)
          } else {
            @caps_desktop_io.DialogResult::Cancelled
          }
        } else if m.buttons.length() > 1 && code == 7 {
          @caps_desktop_io.DialogResult::ButtonIndex(1)
        } else {
          @caps_desktop_io.DialogResult::ButtonIndex(0)
        }
      } catch {
        _ => @caps_desktop_io.DialogResult::Cancelled
      }
    }
  }
}

///|
