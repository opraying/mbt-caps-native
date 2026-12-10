///|
/// Platform implementation of `opraying/caps/Background` (WindowsBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsBackgroundDriver {
  priv headless : Bool
  priv fallback : @caps_background.MemoryBackgroundDriver
}

///|
/// Create a new `WindowsBackgroundDriver`.
pub fn WindowsBackgroundDriver::new(
  headless~ : Bool = false,
) -> WindowsBackgroundDriver {
  { headless, fallback: @caps_background.MemoryBackgroundDriver::new(), }
}

///|
fn WindowsBackgroundDriver::sync_execution_state(
  self : WindowsBackgroundDriver,
) -> Unit {
  if self.headless || !win_desktop_supported() {
    return
  }
  let active = self.fallback.active_short_task_count() > 0 ||
    self.fallback.active_foreground_count() > 0
  ignore(
    @Winbase.thread_execution_state(
      windows_execution_state_flags(false, active),
    ),
  )
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_background.BackgroundDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if self.headless {
    let res = @caps_background.BackgroundDriver::begin_short_task(
      self.fallback,
      name,
    )
    self.sync_execution_state()
    res
  } else {
    Err("Windows background short-task scheduler is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn end_short_task(
  self,
  id,
) {
  if self.headless {
    let ok = @caps_background.BackgroundDriver::end_short_task(
      self.fallback,
      id,
    )
    self.sync_execution_state()
    ok
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if self.headless {
    let res = @caps_background.BackgroundDriver::start_foreground_task(
      self.fallback,
      spec,
    )
    self.sync_execution_state()
    res
  } else {
    Err("Windows foreground task bridge is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn update_foreground_progress(
  self,
  id,
  progress,
) {
  if self.headless {
    @caps_background.BackgroundDriver::update_foreground_progress(
      self.fallback,
      id,
      progress,
    )
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if self.headless {
    let ok = @caps_background.BackgroundDriver::stop_foreground_task(
      self.fallback,
      id,
    )
    self.sync_execution_state()
    ok
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if self.headless {
    @caps_background.BackgroundDriver::schedule_periodic(self.fallback, spec)
  } else {
    Err("Windows Task Scheduler periodic tasks are not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for WindowsBackgroundDriver with fn cancel_periodic(
  self,
  id,
) {
  if self.headless {
    @caps_background.BackgroundDriver::cancel_periodic(self.fallback, id)
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 7. WindowsSpeechDriver
// ---------------------------------------------------------------------------

///|
/// Windows SAPI / OneCore TTS & SpeechRecognizer driver with host-safe fallback.
