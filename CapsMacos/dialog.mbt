///|
/// Platform implementation of `opraying/caps` (dialog) (MacosDialogDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosDialogDriver {
  headless : Bool
  window_fn : () -> @AppKit.NSWindow?
}

///|
pub fn MacosDialogDriver::new(
  headless~ : Bool = false,
  window_fn~ : () -> @AppKit.NSWindow? = fn() { None },
) -> MacosDialogDriver {
  { headless, window_fn, }
}

///|
pub extend MacosDialogDriver with @caps_desktop_io.DialogDriver::{
  show_dialog,
  show_dialog_async,
}

///|
pub impl @caps_desktop_io.DialogDriver for MacosDialogDriver with fn show_dialog_async(
  self,
  spec,
  on_complete,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => {
      let res : Result[
        @caps_desktop_io.DialogResult,
        @caps_desktop_io.DesktopIoError,
      ] = Ok(@caps_desktop_io.decode_dialog_result(raw)) catch { e => Err(e) }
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
  if self.headless {
    on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
    return
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(s) => {
      let exts = collect_filter_extensions(s.filters)
      let title_opt = if s.title == "" { None } else { Some(s.title) }
      let dir_url = match s.default_path {
        Some(p) if p != "" => Some(@Foundation.NSURL::file_url_with_path(p))
        _ => None
      }
      match
        @AppKit.NSOpenPanel::new_configured(
          title?=title_opt,
          prompt?=s.button_label,
          directory_url?=dir_url,
          extensions=exts,
          can_choose_files=s.can_choose_files,
          can_choose_directories=s.can_choose_directories,
          allows_multiple_selection=s.multi_select,
        ) {
        Some(panel) =>
          panel.present(window?=(self.window_fn)(), fn(urls) {
            let paths : Array[String] = []
            for u in urls {
              match u.path() {
                Some(p) if p != "" => paths.push(p)
                _ => ()
              }
            }
            if paths.is_empty() {
              on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
            } else {
              on_complete(Ok(@caps_desktop_io.DialogResult::Paths(paths)))
            }
          })
        None => on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
      }
    }
    @caps_desktop_io.DialogSpec::SaveFile(s) => {
      let exts = collect_filter_extensions(s.filters)
      let title_opt = if s.title == "" { None } else { Some(s.title) }
      let dir_url = match s.default_path {
        Some(p) if p != "" => Some(@Foundation.NSURL::file_url_with_path(p))
        _ => None
      }
      match
        @AppKit.NSSavePanel::new_configured(
          title?=title_opt,
          prompt?=s.button_label,
          directory_url?=dir_url,
          default_name?=s.default_name,
          extensions=exts,
        ) {
        Some(panel) =>
          panel.present(window?=(self.window_fn)(), fn(url_opt) {
            let saved = match url_opt {
              Some(u) =>
                match u.path() {
                  Some(p) if p != "" => Some(p)
                  _ => None
                }
              None => None
            }
            match saved {
              Some(p) =>
                on_complete(
                  Ok(@caps_desktop_io.DialogResult::SavedPath(Some(p))),
                )
              None => on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
            }
          })
        None => on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
      }
    }
    @caps_desktop_io.DialogSpec::MessageBox(_) => {
      let res : Result[
        @caps_desktop_io.DialogResult,
        @caps_desktop_io.DesktopIoError,
      ] = Ok(self.show_dialog(spec)) catch { e => Err(e) }
      on_complete(res)
    }
  }
}

///|
pub impl @caps_desktop_io.DialogDriver for MacosDialogDriver with fn show_dialog(
  self,
  spec,
) {
  ignore(self.window_fn)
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
  if self.headless {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(s) => {
      let exts = collect_filter_extensions(s.filters)
      let title_opt = if s.title == "" { None } else { Some(s.title) }
      let dir_url = match s.default_path {
        Some(p) if p != "" => Some(@Foundation.NSURL::file_url_with_path(p))
        _ => None
      }
      match
        @AppKit.NSOpenPanel::new_configured(
          title?=title_opt,
          prompt?=s.button_label,
          directory_url?=dir_url,
          extensions=exts,
          can_choose_files=s.can_choose_files,
          can_choose_directories=s.can_choose_directories,
          allows_multiple_selection=s.multi_select,
        ) {
        Some(panel) => {
          let resp = panel.as_nssavepanel().run_modal()
          if resp == @AppKit.NS_MODAL_RESPONSE_OK {
            let paths : Array[String] = []
            for u in panel.urls().to_array() {
              match u.path() {
                Some(p) if p != "" => paths.push(p)
                _ => ()
              }
            }
            @caps_desktop_io.DialogResult::Paths(paths)
          } else {
            @caps_desktop_io.DialogResult::Cancelled
          }
        }
        None => @caps_desktop_io.DialogResult::Cancelled
      }
    }
    @caps_desktop_io.DialogSpec::SaveFile(s) => {
      let exts = collect_filter_extensions(s.filters)
      let title_opt = if s.title == "" { None } else { Some(s.title) }
      let dir_url = match s.default_path {
        Some(p) if p != "" => Some(@Foundation.NSURL::file_url_with_path(p))
        _ => None
      }
      match
        @AppKit.NSSavePanel::new_configured(
          title?=title_opt,
          prompt?=s.button_label,
          directory_url?=dir_url,
          default_name?=s.default_name,
          extensions=exts,
        ) {
        Some(panel) => {
          let resp = panel.run_modal()
          if resp == @AppKit.NS_MODAL_RESPONSE_OK {
            let saved = match panel.url() {
              Some(u) => u.path()
              None => None
            }
            @caps_desktop_io.DialogResult::SavedPath(saved)
          } else {
            @caps_desktop_io.DialogResult::Cancelled
          }
        }
        None => @caps_desktop_io.DialogResult::Cancelled
      }
    }
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let alert = @AppKit.NSAlert::new()
      alert.set_message_text(if m.title == "" { m.message } else { m.title })
      if m.title != "" {
        let info = match m.detail {
          Some(d) if d != "" => "\{m.message}\n\n\{d}"
          _ => m.message
        }
        alert.set_informative_text(info)
      }
      alert.set_alert_style(
        match m.kind {
          @caps_desktop_io.MessageBoxKind::Warning =>
            @AppKit.NSAlertStyle::warning()
          @caps_desktop_io.MessageBoxKind::Error =>
            @AppKit.NSAlertStyle::critical()
          @caps_desktop_io.MessageBoxKind::Info
          | @caps_desktop_io.MessageBoxKind::Question =>
            @AppKit.NSAlertStyle::informational()
        },
      )
      for btn in m.buttons {
        ignore(alert.add_button_with_title(btn))
      }
      let resp = alert.run_modal()
      if resp >= 1000L {
        @caps_desktop_io.DialogResult::ButtonIndex((resp - 1000L).to_int())
      } else {
        @caps_desktop_io.DialogResult::Cancelled
      }
    }
  }
}

///|
/// Native macOS notifications over `UserNotifications.framework`.
/// Uses `UNUserNotificationCenter::current_checked()` so unbundled test binaries
/// never abort in `dispatch_once`.
