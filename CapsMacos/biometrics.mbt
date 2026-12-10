///|
/// Platform implementation of `opraying/caps/Biometrics` (MacosBiometricsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosBiometricsDriver {
  headless : Bool
}

///|
pub fn MacosBiometricsDriver::new(
  headless~ : Bool = false,
) -> MacosBiometricsDriver {
  { headless, }
}

///|
pub impl @caps_biometrics.BiometricDriver for MacosBiometricsDriver with fn availability(
  self,
) {
  if self.headless {
    return @caps_biometrics.BiometricStatus::Available(TouchId)
  }
  let ctx = @LocalAuthentication.LAContext::new()
  try {
    ctx.can_evaluate_policy_error(
      @LocalAuthentication.LAPolicy::device_owner_authentication_with_biometrics(),
    )
    let kind : @caps_biometrics.BiometricKind = match
      @Objc2Runtime.enum_to_i64(ctx.biometry_type()) {
      1L => TouchId
      2L => FaceId
      4L => OpticId
      _ => TouchId
    }
    @caps_biometrics.BiometricStatus::Available(kind)
  } catch {
    err => @caps_biometrics.BiometricStatus::Unavailable("\{err}")
  }
}

///|
let macos_biometrics_in_flight : Ref[Bool] = { val: false, }

///|
/// Non-blocking callback-based Touch ID / biometrics authentication.
/// Preferred on macOS main-thread UI code to avoid nested RunLoop spinning.
pub fn MacosBiometricsDriver::authenticate_with_callback(
  self : MacosBiometricsDriver,
  reason : String,
  on_complete : (@caps_biometrics.BiometricAuthResult) -> Unit,
) -> Unit {
  if self.headless {
    on_complete(@caps_biometrics.BiometricAuthResult::Authenticated)
    return
  }
  if macos_biometrics_in_flight.val {
    on_complete(
      @caps_biometrics.BiometricAuthResult::Failed(
        "biometric authentication already in progress",
      ),
    )
    return
  }
  let ctx = @LocalAuthentication.LAContext::new()
  let policy = @LocalAuthentication.LAPolicy::device_owner_authentication_with_biometrics()
  try ctx.can_evaluate_policy_error(policy) catch {
    err => {
      on_complete(@caps_biometrics.BiometricAuthResult::Failed("\{err}"))
      return
    }
  } noraise {
    _ => ()
  }
  macos_biometrics_in_flight.val = true
  ctx.evaluate_policy(policy, localized_reason=reason, reply=fn(ok, err_opt) {
    let res = if ok {
      @caps_biometrics.BiometricAuthResult::Authenticated
    } else {
      match err_opt {
        Some(e) => @caps_biometrics.BiometricAuthResult::Failed("\{e}")
        None => @caps_biometrics.BiometricAuthResult::Cancelled
      }
    }
    @Dispatch.DispatchQueue::async_main(fn() {
      macos_biometrics_in_flight.val = false
      on_complete(res)
    })
  })
}

///|
/// Non-blocking `async` coroutine Touch ID / biometrics authentication
/// (suspends cleanly via `AsyncQueue` with zero main-thread RunLoop spinning).
pub async fn MacosBiometricsDriver::authenticate_async(
  self : MacosBiometricsDriver,
  reason : String,
) -> @caps_biometrics.BiometricAuthResult {
  let q : @Objc2Runtime.AsyncQueue[@caps_biometrics.BiometricAuthResult] = @Objc2Runtime.AsyncQueue::bounded(
    1,
  )
  self.authenticate_with_callback(reason, fn(res) {
    ignore(q.try_put(res)) catch {
      _ => ()
    }
  })
  q.get() catch {
    _ => @caps_biometrics.BiometricAuthResult::Cancelled
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for MacosBiometricsDriver with fn authenticate(
  self,
  reason,
) {
  if self.headless {
    return @caps_biometrics.BiometricAuthResult::Authenticated
  }
  if macos_biometrics_in_flight.val {
    return @caps_biometrics.BiometricAuthResult::Failed(
      "biometric authentication already in progress",
    )
  }
  match @caps_biometrics.BiometricDriver::availability(self) {
    NotEnrolled => return Failed("biometrics not enrolled")
    Unavailable(msg) => return Failed(msg)
    Available(_) => ()
  }
  macos_biometrics_in_flight.val = true
  defer {
    macos_biometrics_in_flight.val = false
  }
  let ctx = @LocalAuthentication.LAContext::new()
  let done : Ref[Bool] = { val: false, }
  let outcome : Ref[@caps_biometrics.BiometricAuthResult] = {
    val: @caps_biometrics.BiometricAuthResult::Cancelled,
  }
  let sem = if @Objc2Runtime.is_main_thread() {
    None
  } else {
    Some(@Dispatch.DispatchSemaphore::new(value=0L))
  }
  ctx.evaluate_policy(
    @LocalAuthentication.LAPolicy::device_owner_authentication_with_biometrics(),
    localized_reason=reason,
    reply=fn(ok, err_opt) {
      if ok {
        outcome.val = @caps_biometrics.BiometricAuthResult::Authenticated
      } else {
        match err_opt {
          Some(e) =>
            outcome.val = @caps_biometrics.BiometricAuthResult::Failed("\{e}")
          None => outcome.val = @caps_biometrics.BiometricAuthResult::Cancelled
        }
      }
      done.val = true
      match sem {
        Some(s) => ignore(s.signal())
        None => ()
      }
    },
  )
  match sem {
    Some(s) =>
      // Off-main thread: block on semaphore without touching the main RunLoop.
      if !s.wait_ms(15_000L) {
        ctx.invalidate()
      }
    None => {
      // Legacy synchronous trait fallback on main thread; prefer
      // `authenticate_with_callback` / `authenticate_async` to avoid nested
      // RunLoop pumping. Cap at 15s and invalidate the context on timeout.
      let mut spins = 0
      while !done.val && spins < 1500 {
        @Objc2Runtime.pump_main_run_loop_ms(10)
        spins += 1
      }
      if !done.val {
        ctx.invalidate()
      }
    }
  }
  outcome.val
}

///|
/// macOS Camera probe over `@AVFoundation.AVCaptureDevice`.
