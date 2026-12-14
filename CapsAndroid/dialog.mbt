///|
/// Platform implementation of `opraying/caps` (dialog) (`AndroidDialogDriver`)
/// backed by Android SAF `Intent` activity results and `AlertDialog`.
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidDialogDriver {
  headless : Bool
  activity : @AndroidApp.Activity?
  activity_provider : () -> @AndroidApp.Activity?
  simulated_paths : () -> Array[String]?
  pending_sub : Ref[@JniRuntime.Subscription?]
}

///|
pub fn AndroidDialogDriver::new(
  headless~ : Bool = false,
  activity~ : @AndroidApp.Activity? = None,
  activity_provider~ : () -> @AndroidApp.Activity? = fn() { None },
  simulated_paths~ : () -> Array[String]? = fn() { None },
) -> AndroidDialogDriver {
  {
    headless,
    activity,
    activity_provider,
    simulated_paths,
    pending_sub: { val: None },
  }
}

///|
pub extend AndroidDialogDriver with @caps_desktop_io.DialogDriver::{
  show_dialog,
  show_dialog_async,
}

///|
fn android_extract_intent_uris(data : @AndroidContent.Intent?) -> Array[String] {
  let out : Array[String] = []
  match data {
    Some(res) => {
      match res.clip_data() {
        Some(clip) => {
          let count = clip.item_count()
          for i = 0; i < count; i = i + 1 {
            match clip.get_item_at(i) {
              Some(item) =>
                match item.uri() {
                  Some(uri) => {
                    let s = uri.to_string()
                    if s != "" {
                      out.push(s)
                    }
                  }
                  None => ()
                }
              None => ()
            }
          }
        }
        None => ()
      }
      if out.is_empty() {
        match res.data() {
          Some(uri) => {
            let s = uri.to_string()
            if s != "" {
              out.push(s)
            }
          }
          None => ()
        }
      }
    }
    None => ()
  }
  out
}

///|
pub impl @caps_desktop_io.DialogDriver for AndroidDialogDriver with fn show_dialog_async(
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
  match (spec, (self.simulated_paths)()) {
    (@caps_desktop_io.DialogSpec::OpenFile(_), Some(paths)) if !paths.is_empty() => {
      on_complete(Ok(@caps_desktop_io.DialogResult::Paths(paths)))
      return
    }
    (@caps_desktop_io.DialogSpec::SaveFile(_), Some(paths)) if !paths.is_empty() => {
      on_complete(Ok(@caps_desktop_io.DialogResult::SavedPath(Some(paths[0]))))
      return
    }
    _ => ()
  }
  if self.headless || !@JniRuntime.is_android() {
    on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
    return
  }
  let act = match (self.activity_provider)() {
    Some(a) => a
    None =>
      match self.activity {
        Some(a) => a
        None => {
          on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
          return
        }
      }
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(s) => {
      let intent = if s.can_choose_directories && !s.can_choose_files {
        @AndroidContent.Intent::new_string(
          @AndroidContent.Intent_ACTION_OPEN_DOCUMENT_TREE,
        )
      } else {
        let i = @AndroidContent.Intent::new_string(
          @AndroidContent.Intent_ACTION_OPEN_DOCUMENT,
        )
        ignore(i.add_category(@AndroidContent.Intent_CATEGORY_OPENABLE))
        ignore(i.set_type(Some("*/*")))
        if s.multi_select {
          ignore(
            i.put_extra_bool(@AndroidContent.Intent_EXTRA_ALLOW_MULTIPLE, true),
          )
        }
        i
      }
      let sub = act.start_activity_for_result_callback(intent, fn(code, data) {
        if code == @AndroidApp.Activity_RESULT_OK {
          let uris = android_extract_intent_uris(data)
          if uris.is_empty() {
            on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
          } else {
            on_complete(Ok(@caps_desktop_io.DialogResult::Paths(uris)))
          }
        } else {
          on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
        }
      })
      match self.pending_sub.val {
        Some(prev) => prev.cancel()
        None => ()
      }
      self.pending_sub.val = Some(sub)
    }
    @caps_desktop_io.DialogSpec::SaveFile(s) => {
      let intent = @AndroidContent.Intent::new_string(
        @AndroidContent.Intent_ACTION_CREATE_DOCUMENT,
      )
      ignore(intent.add_category(@AndroidContent.Intent_CATEGORY_OPENABLE))
      ignore(intent.set_type(Some("*/*")))
      let default_name = match s.default_name {
        Some(n) if n != "" => n
        _ => "untitled.bin"
      }
      ignore(
        intent.put_extra(
          @AndroidContent.Intent_EXTRA_TITLE,
          Some(default_name),
        ),
      )
      let sub = act.start_activity_for_result_callback(intent, fn(code, data) {
        if code == @AndroidApp.Activity_RESULT_OK {
          match data {
            Some(res) =>
              match res.data() {
                Some(uri) => {
                  let uri_s = uri.to_string()
                  if uri_s != "" {
                    on_complete(
                      Ok(@caps_desktop_io.DialogResult::SavedPath(Some(uri_s))),
                    )
                  } else {
                    on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
                  }
                }
                None => on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
              }
            None => on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
          }
        } else {
          on_complete(Ok(@caps_desktop_io.DialogResult::Cancelled))
        }
      })
      match self.pending_sub.val {
        Some(prev) => prev.cancel()
        None => ()
      }
      self.pending_sub.val = Some(sub)
    }
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let title_text = m.title
      let body_text = match m.detail {
        Some(d) if d != "" => "\{m.message}\n\n\{d}"
        _ => m.message
      }
      let settled : Ref[Bool] = { val: false }
      let finish = fn(res : @caps_desktop_io.DialogResult) {
        if !settled.val {
          settled.val = true
          on_complete(Ok(res))
        }
      }
      try {
        let ui_work = @JavaLang.Runnable::implement(() => {
          let builder = @AndroidApp.AlertDialog_Builder::new(act)
          if title_text != "" {
            ignore(builder.set_title(title_text))
          }
          ignore(builder.set_message(body_text))
          let btns = if m.buttons.length() > 0 { m.buttons } else { ["OK"] }
          if btns.length() > 0 {
            let l0 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                finish(@caps_desktop_io.DialogResult::ButtonIndex(0))
              },
            )
            ignore(builder.set_positive_button(btns[0], l0))
          }
          if btns.length() > 1 {
            let l1 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                finish(@caps_desktop_io.DialogResult::ButtonIndex(1))
              },
            )
            ignore(builder.set_negative_button(btns[1], l1))
          }
          if btns.length() > 2 {
            let l2 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                finish(@caps_desktop_io.DialogResult::ButtonIndex(2))
              },
            )
            ignore(builder.set_neutral_button(btns[2], l2))
          }
          let cancel_l = @AndroidContent.DialogInterface_OnCancelListener::implement(fn(
              _d,
            ) {
              finish(@caps_desktop_io.DialogResult::Cancelled)
            },
          )
          ignore(builder.set_on_cancel_listener(cancel_l))
          ignore(builder.show())
        })
        act.run_on_ui_thread(ui_work)
      } catch {
        _ => finish(@caps_desktop_io.DialogResult::Cancelled)
      }
    }
  }
}

///|
pub impl @caps_desktop_io.DialogDriver for AndroidDialogDriver with fn show_dialog(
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
  match (spec, (self.simulated_paths)()) {
    (@caps_desktop_io.DialogSpec::OpenFile(_), Some(paths)) if !paths.is_empty() =>
      return @caps_desktop_io.DialogResult::Paths(paths)
    (@caps_desktop_io.DialogSpec::SaveFile(_), Some(paths)) if !paths.is_empty() =>
      return @caps_desktop_io.DialogResult::SavedPath(Some(paths[0]))
    _ => ()
  }
  if self.headless || !@JniRuntime.is_android() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let act = match (self.activity_provider)() {
    Some(a) => a
    None =>
      match self.activity {
        Some(a) => a
        None => return @caps_desktop_io.DialogResult::Cancelled
      }
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(_) => @caps_desktop_io.DialogResult::Cancelled
    @caps_desktop_io.DialogSpec::SaveFile(_) => @caps_desktop_io.DialogResult::Cancelled
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let title_text = m.title
      let body_text = match m.detail {
        Some(d) if d != "" => "\{m.message}\n\n\{d}"
        _ => m.message
      }
      try {
        let ui_work = @JavaLang.Runnable::implement(() => {
          let builder = @AndroidApp.AlertDialog_Builder::new(act)
          if title_text != "" {
            ignore(builder.set_title(title_text))
          }
          ignore(builder.set_message(body_text))
          if m.buttons.length() > 0 {
            let l0 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                ()
              },
            )
            ignore(builder.set_positive_button(m.buttons[0], l0))
          }
          if m.buttons.length() > 1 {
            let l1 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                ()
              },
            )
            ignore(builder.set_negative_button(m.buttons[1], l1))
          }
          if m.buttons.length() > 2 {
            let l2 = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                _d,
                _w,
              ) {
                ()
              },
            )
            ignore(builder.set_neutral_button(m.buttons[2], l2))
          }
          ignore(builder.show())
        })
        act.run_on_ui_thread(ui_work)
        let idx = if m.default_id >= 0 && m.default_id < m.buttons.length() {
          m.default_id
        } else {
          0
        }
        @caps_desktop_io.DialogResult::ButtonIndex(idx)
      } catch {
        _ => @caps_desktop_io.DialogResult::Cancelled
      }
    }
  }
}
