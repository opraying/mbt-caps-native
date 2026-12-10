///|
/// Platform implementation of `opraying/caps/Biometrics` (AndroidBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidBiometricsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
}

///|
pub fn AndroidBiometricsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidBiometricsDriver {
  { headless, context, activity, }
}

///|
pub impl @caps_biometrics.BiometricDriver for AndroidBiometricsDriver with fn availability(
  self,
) {
  if self.headless || !@JniRuntime.is_android() {
    return @caps_biometrics.BiometricStatus::Available(Fingerprint)
  }
  match self.context {
    Some(ctx) => {
      let mgr = @AndroidxBiometric.BiometricManager::from(ctx)
      match mgr.can_authenticate() {
        @AndroidxBiometric.BiometricManager_BIOMETRIC_SUCCESS =>
          @caps_biometrics.BiometricStatus::Available(Fingerprint)
        @AndroidxBiometric.BiometricManager_BIOMETRIC_ERROR_NONE_ENROLLED =>
          @caps_biometrics.BiometricStatus::NotEnrolled
        code =>
          @caps_biometrics.BiometricStatus::Unavailable(
            "biometric code \{code}",
          )
      }
    }
    None => @caps_biometrics.BiometricStatus::Unavailable("no Android Context")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for AndroidBiometricsDriver with fn authenticate(
  self,
  reason,
) {
  if self.headless || !@JniRuntime.is_android() {
    return @caps_biometrics.BiometricAuthResult::Authenticated
  }
  match self.activity {
    Some(act) =>
      match @AndroidxFragmentApp.FragmentActivity::cast(act) {
        Some(frag_act) => {
          let outcome : Ref[@caps_biometrics.BiometricAuthResult] = {
            val: @caps_biometrics.BiometricAuthResult::Cancelled,
          }
          let info = @AndroidxBiometric.BiometricPrompt_PromptInfo_Builder::new()
            .set_title(reason)
            .set_negative_button_text("Cancel")
            .build()
          try {
            let cb = @AndroidxBiometric.BiometricPrompt_AuthenticationCallback::from_impl(AndroidBiometricCallbackImpl::{
                on_done: fn(res) { outcome.val = res },
              },
            )
            let prompt = @AndroidxBiometric.BiometricPrompt::new_fragment_activity_authentication_callback(
              frag_act, cb,
            )
            prompt.authenticate(info)
            outcome.val
          } catch {
            err => @caps_biometrics.BiometricAuthResult::Failed("\{err}")
          }
        }
        None =>
          if @AndroidHardwareBiometrics.BiometricPrompt_Builder::new_available() &&
            @AndroidHardwareBiometrics.BiometricPrompt_AuthenticationCallback::from_impl_available() &&
            @AndroidContent.Context::main_executor_available() {
            let outcome : Ref[@caps_biometrics.BiometricAuthResult] = {
              val: @caps_biometrics.BiometricAuthResult::Cancelled,
            }
            try {
              match act.as_context().main_executor() {
                Some(executor) => {
                  let neg = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
                      _d,
                      _w,
                    ) {
                      outcome.val = @caps_biometrics.BiometricAuthResult::Cancelled
                    },
                  )
                  let builder = @AndroidHardwareBiometrics.BiometricPrompt_Builder::new(
                    act,
                  )
                  ignore(builder.set_title(reason))
                  ignore(builder.set_negative_button("Cancel", executor, neg))
                  let prompt = builder.build()
                  let cb = @AndroidHardwareBiometrics.BiometricPrompt_AuthenticationCallback::from_impl(PlatformBiometricCallbackImpl::{
                      on_done: fn(res) { outcome.val = res },
                    },
                  )
                  let cancel = @AndroidOs.CancellationSignal::new()
                  prompt.authenticate(cancel, executor, cb)
                  outcome.val
                }
                None =>
                  @caps_biometrics.BiometricAuthResult::Failed(
                    "no main Executor for platform BiometricPrompt",
                  )
              }
            } catch {
              err => @caps_biometrics.BiometricAuthResult::Failed("\{err}")
            }
          } else {
            @caps_biometrics.BiometricAuthResult::Failed(
              "BiometricPrompt requires FragmentActivity or Android API 28+",
            )
          }
      }
    None => @caps_biometrics.BiometricAuthResult::Failed("no Android Activity")
  }
}

///|
/// Android `NsdManager` DNS-SD service discovery driver (`@AndroidNetNsd`).
