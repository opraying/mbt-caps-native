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
let ios_scoped_url_order : Array[String] = []

///|
const IOS_SCOPED_URL_MAX : Int32 = 4096

///|
fn ios_register_scoped_url(path : String, url : @Foundation.NSURL) -> Unit {
  if !ios_scoped_urls.contains(path) {
    while ios_scoped_urls.length() >= IOS_SCOPED_URL_MAX &&
          !ios_scoped_url_order.is_empty() {
      let oldest = ios_scoped_url_order.remove(0)
      ignore(ios_scoped_urls.remove(oldest))
    }
    ios_scoped_url_order.push(path)
  }
  ios_scoped_urls[path] = url
}

///|
fn ios_unregister_scoped_url(path : String) -> Unit {
  if ios_scoped_urls.contains(path) {
    ios_scoped_urls.remove(path)
    let mut i = 0
    while i < ios_scoped_url_order.length() {
      if ios_scoped_url_order[i] == path {
        ignore(ios_scoped_url_order.remove(i))
      } else {
        i += 1
      }
    }
  }
}

///|
fn ios_lookup_scoped_url(path : String) -> @Foundation.NSURL? {
  ios_scoped_urls.get(path)
}

///|
fn ios_open_content_types(
  spec : @caps_desktop_io.OpenFileDialogSpec,
) -> Array[@UniformTypeIdentifiers.UTType] {
  let out : Array[@UniformTypeIdentifiers.UTType] = []
  let seen : Map[String, Bool] = Map([])
  let push_unique = fn(ut : @UniformTypeIdentifiers.UTType) {
    let id = ut.identifier_str()
    if id == "" || !seen.contains(id) {
      if id != "" {
        seen[id] = true
      }
      out.push(ut)
    }
  }
  if spec.can_choose_directories {
    match @UniformTypeIdentifiers.ut_type_folder() {
      Some(folder) => push_unique(folder)
      None =>
        match @UniformTypeIdentifiers.UTType::from_identifier("public.folder") {
          Some(folder) => push_unique(folder)
          None => ()
        }
    }
  }
  if spec.can_choose_files {
    let mut matched_filter = false
    for f in spec.filters {
      for raw_ext in f.extensions {
        let trimmed = raw_ext.trim().to_owned()
        let ext = if trimmed.has_prefix(".") {
          trimmed[1:].to_owned()
        } else {
          trimmed
        }
        if ext == "" || ext == "*" {
          continue
        }
        match @UniformTypeIdentifiers.UTType::from_extension(ext) {
          Some(ut) => {
            matched_filter = true
            push_unique(ut)
          }
          None => ()
        }
      }
    }
    if !matched_filter {
      match @UniformTypeIdentifiers.ut_type_item() {
        Some(item) => push_unique(item)
        None =>
          match @UniformTypeIdentifiers.UTType::from_identifier("public.item") {
            Some(item) => push_unique(item)
            None => ()
          }
      }
    }
  }
  out
}

///|
fn ios_present_doc_picker_open_async(
  presenter_fn : () -> @UIKit.UIViewController?,
  spec : @caps_desktop_io.OpenFileDialogSpec,
  on_complete : (@caps_desktop_io.DialogResult) -> Unit,
) -> Unit {
  let presenter = match ios_top_presenter(presenter_fn) {
    Some(vc) => vc
    None => {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  let content_types = ios_open_content_types(spec)
  let directory_url = match spec.default_path {
    Some(p) if p != "" => Some(@Foundation.NSURL::file_url_with_path(p))
    _ => None
  }
  let picker = match
    @UIKit.UIDocumentPickerViewController::new_for_opening(
      content_types=content_types[:],
      allows_multiple_selection=spec.multi_select,
      as_copy=false,
      directory_url?,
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
  let buf = StringBuilder()
  for ch in after_backslash {
    let code = ch.to_int()
    if code >= 0x20 && code != 0x7F {
      buf.write_char(ch)
    }
  }
  let base = buf.to_string().trim().to_owned()
  if base == "" || base == "." || base == ".." {
    "document.bin"
  } else {
    base
  }
}

///|
let ios_save_staging_seq : Ref[Int32] = { val: 0, }

///|
fn ios_stage_save_temp(
  default_name : String,
) -> (String, String, @Foundation.NSURL)? {
  let fname = ios_sanitize_save_filename(default_name)
  let tmp_dir = @Foundation.ns_temporary_directory()
  let seq = ios_save_staging_seq.val + 1
  ios_save_staging_seq.val = seq
  let staging_dir = if tmp_dir.has_suffix("/") {
    tmp_dir + "mbt-save-\{seq}"
  } else {
    tmp_dir + "/mbt-save-\{seq}"
  }
  if !fs_ensure_dir(staging_dir) {
    return None
  }
  let tmp_path = staging_dir + "/" + fname
  let tmp_url = @Foundation.NSURL::file_url_with_path(tmp_path)
  if !@Foundation.NSData::from_bytes(b"").write_to_url_atomically(tmp_url, true) {
    ignore(fs_remove(staging_dir, true))
    return None
  }
  Some((staging_dir, tmp_path, tmp_url))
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
  let (staging_dir, _tmp_path, tmp_url) = match
    ios_stage_save_temp(default_name) {
    Some(staged) => staged
    None => {
      on_complete(@caps_desktop_io.DialogResult::Cancelled)
      return
    }
  }
  let picker = match
    @UIKit.UIDocumentPickerViewController::new_for_exporting(
      [tmp_url][:],
      as_copy=false,
    ) {
    Some(p) => p
    None => {
      ignore(fs_remove(staging_dir, true))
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
      Some(p) => {
        if !p.has_prefix(staging_dir + "/") && p != staging_dir {
          ignore(fs_remove(staging_dir, true))
        }
        on_complete(@caps_desktop_io.DialogResult::SavedPath(Some(p)))
      }
      None => {
        ignore(fs_remove(staging_dir, true))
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
      ios_present_doc_picker_open_async(self.presenter_fn, o, finish)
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
