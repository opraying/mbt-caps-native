///|
/// Platform implementation of `opraying/caps/DesktopIo` `DialogDriver` on tvOS
/// (`TvOsDialogDriver`) presenting `UIAlertController` on the top
/// `UIViewController` for `MessageBox` dialogs (and returning `Cancelled`
/// honestly for `OpenFile`/`SaveFile` since tvOS has no document picker).

///|
pub struct TvOsDialogDriver {
  headless : Bool
  presenter_fn : () -> @UIKit.UIViewController?
}

///|
pub fn TvOsDialogDriver::new(
  headless~ : Bool = false,
  presenter_fn~ : () -> @UIKit.UIViewController? = fn() { None },
) -> TvOsDialogDriver {
  { headless, presenter_fn, }
}

///|
fn tvos_top_presenter(
  presenter_fn : () -> @UIKit.UIViewController?,
) -> @UIKit.UIViewController? {
  let base_opt = match presenter_fn() {
    Some(vc) => Some(vc)
    None =>
      match @UIKit.UIApplication::shared_application() {
        Some(app) =>
          match app.active_key_window() {
            Some(win) => win.root_view_controller()
            None => None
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
pub impl @caps_desktop_io.DialogDriver for TvOsDialogDriver with fn show_dialog(
  self,
  spec,
) {
  match @env.get_env_var("CAPS_MOCK_DIALOG_RESPONSE") {
    Some(raw) if raw != "" => return @caps_desktop_io.decode_dialog_result(raw)
    _ => ()
  }
  if self.headless || !@UIKit.is_uikit_available() {
    return @caps_desktop_io.DialogResult::Cancelled
  }
  match spec {
    @caps_desktop_io.DialogSpec::OpenFile(_)
    | @caps_desktop_io.DialogSpec::SaveFile(_) =>
      @caps_desktop_io.DialogResult::Cancelled
    @caps_desktop_io.DialogSpec::MessageBox(m) => {
      let presenter = match tvos_top_presenter(self.presenter_fn) {
        Some(vc) => vc
        None => return @caps_desktop_io.DialogResult::Cancelled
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
      let chosen : Ref[Int32?] = { val: None, }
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
          handler=fn(_act) { chosen.val = Some(idx) },
        )
        alert.add_action(action)
      }
      presenter.present_view_controller(
        alert.as_uiviewcontroller(),
        animated=true,
        completion=fn() { () },
      )
      while chosen.val is None {
        @Objc2Runtime.pump_main_run_loop_ms(16)
      }
      match chosen.val {
        Some(idx) => @caps_desktop_io.DialogResult::ButtonIndex(idx)
        None => @caps_desktop_io.DialogResult::Cancelled
      }
    }
  }
}
