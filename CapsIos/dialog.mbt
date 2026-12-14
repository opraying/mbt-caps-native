///|
/// Platform implementation of `opraying/caps` (dialog) (`IosDialogDriver`) over UIKit
/// `UIAlertController` (message boxes) and `UIDocumentPickerViewController`
/// (open/save file panels with security-scoped URL staging into sandbox temp).

///|
pub struct IosDialogDriver {
  headless : Bool
  presenter_fn : () -> @UIKit.UIViewController?
}

///|
pub fn IosDialogDriver::new(
  headless~ : Bool = false,
  presenter_fn~ : () -> @UIKit.UIViewController? = fn() { None },
) -> IosDialogDriver {
  { headless, presenter_fn, }
}

///|
pub extend IosDialogDriver with @caps_desktop_io.DialogDriver::{show_dialog}

///|
pub impl @caps_desktop_io.DialogDriver for IosDialogDriver with fn show_dialog_async(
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
  self.show_dialog_with_callback(spec, fn(res) { on_complete(Ok(res)) })
}

///|
let ios_dialog_in_flight : Ref[Bool] = { val: false, }

///|
fn ios_top_presenter(
  presenter_fn : () -> @UIKit.UIViewController?,
) -> @UIKit.UIViewController? {
  let base_opt = match presenter_fn() {
    Some(vc) => Some(vc)
    None =>
      match @UIKit.UIApplication::shared_application() {
        Some(app) => {
          let mut found : @UIKit.UIViewController? = None
          for scene in app.connected_scenes().iter() {
            if @UIKit.UIWindowScene::cast(scene) is Some(ws) {
              for win in ws.windows().iter() {
                if win.is_key_window() {
                  if win.root_view_controller() is Some(rvc) {
                    found = Some(rvc)
                    break
                  }
                }
              }
              if found is None {
                for win in ws.windows().iter() {
                  if win.root_view_controller() is Some(rvc) {
                    found = Some(rvc)
                    break
                  }
                }
              }
            }
            if found is Some(_) {
              break
            }
          }
          match found {
            Some(rvc) => Some(rvc)
            None =>
              match app.active_key_window() {
                Some(win) => win.root_view_controller()
                None => None
              }
          }
        }
        None => None
      }
  }
  let mut cur = base_opt
  let mut steps = 0
  while steps < 16 {
    match cur {
      Some(vc) =>
        match vc.presented_view_controller() {
          Some(next) => {
            cur = Some(next)
            steps = steps + 1
          }
          None => break
        }
      None => break
    }
  }
  cur
}

///|
let ios_scoped_urls : Map[String, @Foundation.NSURL] = Map([])

///|
fn ios_register_scoped_url(path : String, url : @Foundation.NSURL) -> Unit {
  if ios_scoped_urls.length() >= 64 {
    ios_scoped_urls.clear()
  }
  ios_scoped_urls[path] = url
}

///|
fn ios_lookup_scoped_url(path : String) -> @Foundation.NSURL? {
  ios_scoped_urls.get(path)
}

///|
fn ios_present_doc_picker_open_async(
  presenter_fn : () -> @UIKit.UIViewController?,
  multiple : Bool,
  on_complete : (@caps_desktop_io.DialogResult) -> Unit,
) -> Unit {
  let presenter = match ios_top_presenter(presenter_fn) {
    Some(vc) => vc
    None => {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  let picker = match
    @UIKit.UIDocumentPickerViewController::new_for_opening(
      allows_multiple_selection=multiple,
      as_copy=true,
    ) {
    Some(p) => p
    None => {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  picker.present(presenter, animated=true, fn(urls) {
    let out : Array[String] = []
    for url in urls {
      match url.path() {
        Some(p) if p != "" => {
          ios_register_scoped_url(p, url)
          out.push(p)
        }
        _ => ()
      }
    }
    if !out.is_empty() {
      on_complete(@caps_desktop_io.DialogResult::Paths(out))
    } else {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
    }
  })
}

///|
fn ios_sanitize_save_filename(raw : String) -> String {
  let trimmed = raw.trim().to_owned()
  if trimmed == "" {
    return "document.bin"
  }
  let after_slash = match trimmed.rev_find("/") {
    Some(i) => trimmed[i + 1:].to_owned()
    None => trimmed
  }
  let after_backslash = match after_slash.rev_find("\\") {
    Some(i) => after_slash[i + 1:].to_owned()
    None => after_slash
  }
  let after_nul = match after_backslash.rev_find("\u{0}") {
    Some(i) => after_backslash[i + 1:].to_owned()
    None => after_backslash
  }
  let base = after_nul.trim().to_owned()
  if base == "" || base == "." || base == ".." {
    "document.bin"
  } else {
    base
  }
}

///|
fn ios_present_doc_picker_save_async(
  presenter_fn : () -> @UIKit.UIViewController?,
  default_name : String,
  on_complete : (@caps_desktop_io.DialogResult) -> Unit,
) -> Unit {
  let presenter = match ios_top_presenter(presenter_fn) {
    Some(vc) => vc
    None => {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  let fname = ios_sanitize_save_filename(default_name)
  let tmp_dir = @Foundation.ns_temporary_directory()
  let tmp_path = if tmp_dir.has_suffix("/") {
    tmp_dir + fname
  } else {
    tmp_dir + "/" + fname
  }
  let tmp_url = @Foundation.NSURL::file_url_with_path(tmp_path)
  ignore(
    @Foundation.NSData::from_bytes(b"").write_to_url_atomically(tmp_url, true),
  )
  let picker = match
    @UIKit.UIDocumentPickerViewController::new_for_exporting(
      [tmp_url][:],
      as_copy=false,
    ) {
    Some(p) => p
    None => {
      ignore(fs_remove(tmp_path, false))
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  picker.present(presenter, animated=true, fn(urls) {
    let mut saved : String? = None
    for url in urls {
      match url.path() {
        Some(p) if p != "" => {
          ios_register_scoped_url(p, url)
          saved = Some(p)
          break
        }
        _ => ()
      }
    }
    match saved {
      Some(p) => on_complete(@caps_desktop_io.DialogResult::SavedPath(Some(p)))
      None => {
        ignore(fs_remove(tmp_path, false))
        on_complete(@caps_desktop_io.DialogResult::Cancelled)
      }
    }
  })
}

///|
/// Non-blocking callback-based UIKit alert / document picker presentation.
/// Preferred on iOS main-thread UI code to avoid nested RunLoop spinning.
pub fn IosDialogDriver::show_dialog_with_callback(
  self : IosDialogDriver,
  spec : @caps_desktop_io.DialogSpec,
  on_complete : (@caps_desktop_io.DialogResult) -> Unit,
) -> Unit {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => {
      let decoded = @caps_desktop_io.decode_dialog_result(raw) catch {
        _ => @caps_desktop_io.DialogResult::Cancelled
      }
      on_complete(decoded)
      return
    }
    _ => ()
  }
  if self.headless || !@UIKit.is_uikit_available() {
    on_complete(@caps_desktop_io.DialogResult::Cancelled)
    return
  }
  if ios_dialog_in_flight.val {
    on_complete(@caps_desktop_io.DialogResult::Cancelled)
    return
  }
  ios_dialog_in_flight.val = true
  let finish = fn(res : @caps_desktop_io.DialogResult) {
    ios_dialog_in_flight.val = false
    on_complete(res)
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(o) =>
      ios_present_doc_picker_open_async(
        self.presenter_fn,
        o.multi_select,
        finish,
      )
    @caps_desktop_io.DialogSpec::SaveFile(s) =>
      ios_present_doc_picker_save_async(
        self.presenter_fn,
        s.default_name.unwrap_or("document.bin"),
        finish,
      )
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let presenter = match ios_top_presenter(self.presenter_fn) {
        Some(vc) => vc
        None => {
          finish(@caps_desktop_io.DialogResult::Cancelled)
          return
        }
      }
      let title_text = if m.title == "" { m.message } else { m.title }
      let body_opt : @Foundation.NSString? = if m.title == "" {
        m.detail.map(fn(d) { @Foundation.NSString::of(d) })
      } else {
        let body = match m.detail {
          Some(d) if d != "" => "\{m.message}\n\n\{d}"
          _ => m.message
        }
        Some(@Foundation.NSString::of(body))
      }
      let alert = @UIKit.UIAlertController::alert_controller_with_title(
        Some(@Foundation.NSString::of(title_text)),
        message=body_opt,
        preferred_style=@UIKit.UIAlertControllerStyle::alert(),
      )
      if m.buttons.is_empty() {
        let ok_action = @UIKit.UIAlertAction::action_with_title(
          Some(@Foundation.NSString::of("OK")),
          style=@UIKit.UIAlertActionStyle::cancel(),
          handler=fn(_act) { finish(@caps_desktop_io.DialogResult::Cancelled) },
        )
        alert.add_action(ok_action)
      } else {
        for i = 0; i < m.buttons.length(); i = i + 1 {
          let idx = i
          let style = if idx == m.cancel_id {
            @UIKit.UIAlertActionStyle::cancel()
          } else {
            @UIKit.UIAlertActionStyle::default()
          }
          let action = @UIKit.UIAlertAction::action_with_title(
            Some(@Foundation.NSString::of(m.buttons[idx])),
            style~,
            handler=fn(_act) {
              finish(@caps_desktop_io.DialogResult::ButtonIndex(idx))
            },
          )
          alert.add_action(action)
        }
      }
      presenter.present_view_controller(
        alert.as_uiviewcontroller(),
        animated=true,
        completion=fn() { () },
      )
    }
  }
}

///|
/// Non-blocking `async` coroutine UIKit alert / document picker presentation
/// (suspends cleanly via `AsyncQueue` with zero main-thread RunLoop spinning).
pub async fn IosDialogDriver::show_dialog_async(
  self : IosDialogDriver,
  spec : @caps_desktop_io.DialogSpec,
) -> @caps_desktop_io.DialogResult {
  let q : @Objc2Runtime.AsyncQueue[@caps_desktop_io.DialogResult] = @Objc2Runtime.AsyncQueue::bounded(
    1,
  )
  self.show_dialog_with_callback(spec, fn(res) {
    ignore(q.try_put(res)) catch {
      _ => ()
    }
  })
  q.get() catch {
    _ => @caps_desktop_io.DialogResult::Cancelled
  }
}

///|
pub impl @caps_desktop_io.DialogDriver for IosDialogDriver with fn show_dialog(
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
  if self.headless || !@UIKit.is_uikit_available() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  if ios_dialog_in_flight.val {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let done : Ref[Bool] = { val: false, }
  let outcome : Ref[@caps_desktop_io.DialogResult] = {
    val: @caps_desktop_io.DialogResult::Cancelled,
  }
  self.show_dialog_with_callback(spec, fn(res) {
    outcome.val = res
    done.val = true
  })
  // Legacy synchronous trait fallback; prefer `show_dialog_with_callback` /
  // `show_dialog_async` on iOS to avoid nested main-RunLoop pumping.
  // Bounded to 300s to prevent infinite hangs if UIKit drops presentation.
  let mut spins = 0
  while !done.val && spins < 18750 {
    @Objc2Runtime.pump_main_run_loop_ms(16)
    spins += 1
  }
  if !done.val {
    ios_dialog_in_flight.val = false
  }
  outcome.val
}
