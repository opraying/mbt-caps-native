///|
/// Platform implementation of `opraying/caps/Background` (MacosBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosBackgroundDriver {
  headless : Bool
  fallback : &@caps_background.BackgroundDriver
  mut next_token : Int64
  activities : Map[Int64, @Foundation.NSObject]
  schedulers : Map[String, @Foundation.NSBackgroundActivityScheduler]
}

///|
pub fn MacosBackgroundDriver::new(
  headless~ : Bool = false,
) -> MacosBackgroundDriver {
  {
    headless,
    fallback: @caps_background.MemoryBackgroundDriver::new(),
    next_token: 1L,
    activities: Map([]),
    schedulers: Map([]),
  }
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  true
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if self.headless {
    return self.fallback.begin_short_task(name)
  }
  if name.trim().to_owned() == "" {
    return Err("short task name must not be empty")
  }
  let tok_obj = @Foundation.NSProcessInfo::process_info().begin_activity_with_options(
    @Foundation.NSActivityOptions::idle_system_sleep_disabled(),
    reason=name,
  )
  let id = self.next_token
  self.next_token += 1L
  self.activities.set(id, tok_obj)
  Ok(id)
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn end_short_task(
  self,
  token,
) {
  if self.headless {
    return self.fallback.end_short_task(token)
  }
  match self.activities.get(token) {
    Some(obj) => {
      ignore(self.activities.remove(token))
      @Foundation.NSProcessInfo::process_info().end_activity(obj)
      true
    }
    None => false
  }
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if self.headless {
    return self.fallback.start_foreground_task(spec)
  }
  ignore(spec)
  Err("foreground service notifications are not applicable on macOS")
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn update_foreground_progress(
  self,
  id,
  progress,
) {
  if self.headless {
    return self.fallback.update_foreground_progress(id, progress)
  }
  ignore(id)
  ignore(progress)
  false
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if self.headless {
    return self.fallback.stop_foreground_task(id)
  }
  ignore(id)
  false
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if self.headless {
    return self.fallback.schedule_periodic(spec)
  }
  if spec.id.trim().to_owned() == "" {
    return Err("periodic task id must not be empty")
  }
  if spec.interval_sec <= 0L {
    return Err("periodic task interval_sec must be positive")
  }
  match self.schedulers.get(spec.id) {
    Some(old) => old.invalidate()
    None => ()
  }
  let sched = @Foundation.NSBackgroundActivityScheduler::new_with_identifier(
    spec.id,
  )
  sched.set_repeats(true)
  sched.set_interval(spec.interval_sec.to_double())
  self.schedulers.set(spec.id, sched)
  Ok(())
}

///|
pub impl @caps_background.BackgroundDriver for MacosBackgroundDriver with fn cancel_periodic(
  self,
  id,
) {
  if self.headless {
    return self.fallback.cancel_periodic(id)
  }
  match self.schedulers.get(id) {
    Some(sched) => {
      sched.invalidate()
      ignore(self.schedulers.remove(id))
      true
    }
    None => false
  }
}

// ============================================================================
// 7. Speech (`Speech`: SFSpeechRecognizer + `AVFAudio`: AVSpeechSynthesizer)
// ============================================================================

///|
