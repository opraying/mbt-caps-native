///|
/// Platform implementation of `opraying/caps/Background` (LinuxBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxBackgroundDriver {
  priv headless : Bool
  priv fallback : @caps_background.MemoryBackgroundDriver
}

///|
/// Create a new `LinuxBackgroundDriver`.
pub fn LinuxBackgroundDriver::new(
  headless~ : Bool = false,
) -> LinuxBackgroundDriver {
  { headless, fallback: @caps_background.MemoryBackgroundDriver::new(), }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_background.BackgroundDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if self.headless {
    @caps_background.BackgroundDriver::begin_short_task(self.fallback, name)
  } else {
    Err("Linux background short-task portal is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn end_short_task(
  self,
  id,
) {
  if self.headless {
    @caps_background.BackgroundDriver::end_short_task(self.fallback, id)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if self.headless {
    @caps_background.BackgroundDriver::start_foreground_task(
      self.fallback,
      spec,
    )
  } else {
    Err("Linux XDG Desktop Portal Background execution is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn update_foreground_progress(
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
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if self.headless {
    @caps_background.BackgroundDriver::stop_foreground_task(self.fallback, id)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if self.headless {
    @caps_background.BackgroundDriver::schedule_periodic(self.fallback, spec)
  } else {
    Err("Linux systemd user timer scheduling is not yet bound")
  }
}

///|
pub impl @caps_background.BackgroundDriver for LinuxBackgroundDriver with fn cancel_periodic(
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
// 7. LinuxSpeechDriver
// ---------------------------------------------------------------------------

///|
/// Linux Speech Dispatcher (`speechd`) / Piper TTS & STT driver with fallback.
