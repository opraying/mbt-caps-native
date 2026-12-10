///|
/// Platform implementation of `opraying/caps` (dialog) (AndroidDialogDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidDialogDriver {
  headless : Bool
  activity : @AndroidApp.Activity?
}

///|
pub fn AndroidDialogDriver::new(
  headless~ : Bool = false,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidDialogDriver {
  { headless, activity, }
}

///|
pub extend AndroidDialogDriver with @caps_desktop_io.DialogDriver::{show_dialog}

///|
pub impl @caps_desktop_io.DialogDriver for AndroidDialogDriver with fn show_dialog(
  self,
  spec,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => return @caps_desktop_io.decode_dialog_result(raw)
    _ => ()
  }
  if self.headless || !@JniRuntime.is_android() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  let act = match self.activity {
    Some(a) => a
    None => return @caps_desktop_io.DialogResult::Cancelled
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(_) => {
      let intent = @AndroidContent.Intent::new_string(
        "android.intent.action.OPEN_DOCUMENT",
      )
      ignore(intent.add_category("android.intent.category.OPENABLE"))
      ignore(intent.set_type(Some("*/*")))
      @caps_desktop_io.DialogResult::Cancelled
    }
    @caps_desktop_io.DialogSpec::SaveFile(_) => {
      let intent = @AndroidContent.Intent::new_string(
        "android.intent.action.CREATE_DOCUMENT",
      )
      ignore(intent.add_category("android.intent.category.OPENABLE"))
      ignore(intent.set_type(Some("*/*")))
      @caps_desktop_io.DialogResult::Cancelled
    }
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
