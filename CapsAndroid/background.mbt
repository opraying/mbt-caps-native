///|
/// Platform implementation of `opraying/caps/Background` (AndroidBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidBackgroundDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_background.MemoryBackgroundDriver
}

///|
pub fn AndroidBackgroundDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidBackgroundDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_background.MemoryBackgroundDriver::new(supported=true),
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_background.BackgroundDriver::is_supported(self.mem)
  }
  @JniRuntime.is_android() &&
  resolve_android_context(self.context, self.activity) is Some(_)
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if self.headless {
    @caps_background.BackgroundDriver::begin_short_task(self.mem, name)
  } else {
    Err("Android short background tasks are not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn end_short_task(
  self,
  token,
) {
  if self.headless {
    @caps_background.BackgroundDriver::end_short_task(self.mem, token)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if self.headless {
    @caps_background.BackgroundDriver::start_foreground_task(self.mem, spec)
  } else {
    Err("Android ForegroundService bridge is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn update_foreground_progress(
  self,
  id,
  progress,
) {
  if self.headless {
    @caps_background.BackgroundDriver::update_foreground_progress(
      self.mem,
      id,
      progress,
    )
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if self.headless {
    @caps_background.BackgroundDriver::stop_foreground_task(self.mem, id)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if self.headless {
    return @caps_background.BackgroundDriver::schedule_periodic(self.mem, spec)
  }
  if !@JniRuntime.is_android() {
    return Err("Android WorkManager requires Android JNI runtime")
  }
  Err("Android WorkManager PeriodicWorkRequest submission is not yet bound")
}

///|
pub impl @caps_background.BackgroundDriver for AndroidBackgroundDriver with fn cancel_periodic(
  self,
  id,
) {
  if self.headless {
    return @caps_background.BackgroundDriver::cancel_periodic(self.mem, id)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) => {
      let wm = @AndroidxWork.WorkManager::get_instance(ctx)
      ignore(wm.cancel_unique_work(id))
      true
    }
    None => false
  }
}

// ============================================================================
// 7. AndroidSpeechDriver (`@AndroidSpeech` 0.1.11 overlay + `@AndroidSpeechTts`)
// ============================================================================

///|
