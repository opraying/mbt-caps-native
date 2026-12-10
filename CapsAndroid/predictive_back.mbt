///|
/// Platform implementation of `opraying/caps` (predictive_back) (AndroidPredictiveBack).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Predictive back dispatcher hook bridging `OnBackInvokedDispatcher` and
/// `androidx.activity.OnBackPressedCallback`.
pub struct AndroidPredictiveBack {
  callback : @AndroidxActivity.OnBackPressedCallback?
  mut progress : Double
  mut in_gesture : Bool
}

///|
pub fn AndroidPredictiveBack::new(
  enabled~ : Bool = true,
) -> AndroidPredictiveBack {
  let cb = if @JniRuntime.is_android() {
    Some(@AndroidxActivity.OnBackPressedCallback::new(enabled))
  } else {
    None
  }
  { callback: cb, progress: 0.0, in_gesture: false, }
}

///|
pub fn AndroidPredictiveBack::register_on_activity(
  self : AndroidPredictiveBack,
  activity : @AndroidApp.Activity,
  on_back : () -> Unit,
) -> Unit {
  if !@JniRuntime.is_android() {
    return
  }
  try {
    let cb = @AndroidWindow.OnBackInvokedCallback::implement(fn() {
      self.in_gesture = false
      self.progress = 0.0
      match self.callback {
        Some(c) if c.is_enabled() => c.handle_on_back_pressed()
        _ => ()
      }
      on_back()
    })
    activity
    .on_back_invoked_dispatcher()
    .register_on_back_invoked_callback(
      @AndroidWindow.OnBackInvokedDispatcher_PRIORITY_DEFAULT,
      cb,
    )
  } catch {
    _ => ()
  }
}

///|
pub fn AndroidPredictiveBack::set_enabled(
  self : AndroidPredictiveBack,
  enabled : Bool,
) -> Unit {
  match self.callback {
    Some(c) => c.set_enabled(enabled)
    None => ()
  }
}

///|
/// Enter Android Picture-in-Picture mode on `activity` with aspect ratio `(w, h)`.
pub fn enter_android_pip(
  activity : @AndroidApp.Activity,
  aspect_w~ : Int32 = 16,
  aspect_h~ : Int32 = 9,
  auto_enter~ : Bool = true,
  seamless_resize~ : Bool = true,
) -> Bool {
  if !@JniRuntime.is_android() {
    return false
  }
  let builder = @AndroidApp.PictureInPictureParams_Builder::new().set_aspect_ratio(
    @AndroidUtil.Rational::new(aspect_w.max(1), aspect_h.max(1)),
  )
  ignore(builder.set_auto_enter_enabled(auto_enter) catch { _ => builder })
  ignore(
    builder.set_seamless_resize_enabled(seamless_resize) catch {
      _ => builder
    },
  )
  match builder.build() {
    Some(params) =>
      activity.enter_picture_in_picture_mode_picture_in_picture_params(params)
    None => false
  }
}

///|
priv struct AndroidBiometricCallbackImpl {
  on_done : (@caps_biometrics.BiometricAuthResult) -> Unit
}

///|
impl @AndroidxBiometric.BiometricPrompt_AuthenticationCallbackImpl for AndroidBiometricCallbackImpl with fn on_authentication_error(
  self,
  _cb,
  code,
  msg,
) {
  let text = msg.to_string()
  if code == @AndroidxBiometric.BiometricPrompt_ERROR_USER_CANCELED ||
    code == @AndroidxBiometric.BiometricPrompt_ERROR_NEGATIVE_BUTTON ||
    code == @AndroidxBiometric.BiometricPrompt_ERROR_CANCELED {
    (self.on_done)(@caps_biometrics.BiometricAuthResult::Cancelled)
  } else {
    (self.on_done)(@caps_biometrics.BiometricAuthResult::Failed(text))
  }
}

///|
impl @AndroidxBiometric.BiometricPrompt_AuthenticationCallbackImpl for AndroidBiometricCallbackImpl with fn on_authentication_succeeded(
  self,
  _cb,
  _result,
) {
  (self.on_done)(@caps_biometrics.BiometricAuthResult::Authenticated)
}

///|
impl @AndroidxBiometric.BiometricPrompt_AuthenticationCallbackImpl for AndroidBiometricCallbackImpl with fn on_authentication_failed(
  self,
  _cb,
) {
  (self.on_done)(
    @caps_biometrics.BiometricAuthResult::Failed("biometric mismatch"),
  )
}

///|
priv struct PlatformBiometricCallbackImpl {
  on_done : (@caps_biometrics.BiometricAuthResult) -> Unit
}

///|
impl @AndroidHardwareBiometrics.BiometricPrompt_AuthenticationCallbackImpl for PlatformBiometricCallbackImpl with fn on_authentication_error(
  self,
  _cb,
  code,
  msg,
) {
  let text = match msg {
    Some(cs) => cs.to_string()
    None => "biometric error \{code}"
  }
  if code ==
    @AndroidHardwareBiometrics.BiometricPrompt_BIOMETRIC_ERROR_USER_CANCELED ||
    code == @AndroidHardwareBiometrics.BiometricPrompt_BIOMETRIC_ERROR_CANCELED {
    (self.on_done)(@caps_biometrics.BiometricAuthResult::Cancelled)
  } else {
    (self.on_done)(@caps_biometrics.BiometricAuthResult::Failed(text))
  }
}

///|
impl @AndroidHardwareBiometrics.BiometricPrompt_AuthenticationCallbackImpl for PlatformBiometricCallbackImpl with fn on_authentication_succeeded(
  self,
  _cb,
  _result,
) {
  (self.on_done)(@caps_biometrics.BiometricAuthResult::Authenticated)
}

///|
impl @AndroidHardwareBiometrics.BiometricPrompt_AuthenticationCallbackImpl for PlatformBiometricCallbackImpl with fn on_authentication_failed(
  self,
  _cb,
) {
  (self.on_done)(
    @caps_biometrics.BiometricAuthResult::Failed("biometric mismatch"),
  )
}

///|
/// Android `@AndroidxBiometric.BiometricPrompt` + `BiometricManager` driver.
