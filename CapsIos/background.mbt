///|
/// Platform implementation of `opraying/caps/Background` (IosBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosBackgroundDriver {
  headless : Bool
  fallback : &@caps_background.BackgroundDriver
  active_bg_ids : Map[Int64, UInt64]
}

///|
pub fn IosBackgroundDriver::new(
  headless~ : Bool = false,
) -> IosBackgroundDriver {
  {
    headless,
    fallback: @caps_background.MemoryBackgroundDriver::new(),
    active_bg_ids: Map([]),
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  ios_native_active(self.headless)
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn begin_short_task(
  self,
  name,
) {
  if self.headless {
    return self.fallback.begin_short_task(name)
  }
  if !ios_native_active(self.headless) {
    return Err("iOS background tasks require UIKit runtime")
  }
  if name.trim().to_owned() == "" {
    return Err("short task name must not be empty")
  }
  match @UIKit.UIApplication::shared_application() {
    Some(app) => {
      let invalid = @UIKit.ui_background_task_invalid().reinterpret_as_uint64()
      let id_slot : Ref[UInt64] = { val: invalid, }
      let bg_id = app.begin_background_task_with_name(
        Some(@Foundation.NSString::new_with_string(name)),
        expiration_handler=fn() {
          let cur = id_slot.val
          if cur != invalid {
            id_slot.val = invalid
            let tok = cur.reinterpret_as_int64()
            if self.active_bg_ids.get(tok) is Some(_) {
              ignore(self.active_bg_ids.remove(tok))
              app.end_background_task(cur)
            }
          }
        },
      )
      if bg_id == invalid {
        return Err(
          "iOS denied background task allocation (UIBackgroundTaskInvalid)",
        )
      }
      id_slot.val = bg_id
      let token = bg_id.reinterpret_as_int64()
      self.active_bg_ids.set(token, bg_id)
      Ok(token)
    }
    None => Err("UIApplication unavailable")
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn end_short_task(
  self,
  token,
) {
  if self.headless {
    return self.fallback.end_short_task(token)
  }
  if !ios_native_active(self.headless) {
    return false
  }
  match self.active_bg_ids.get(token) {
    Some(bg_id) => {
      ignore(self.active_bg_ids.remove(token))
      match @UIKit.UIApplication::shared_application() {
        Some(app) => {
          app.end_background_task(bg_id)
          true
        }
        None => false
      }
    }
    None => false
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn start_foreground_task(
  self,
  spec,
) {
  if self.headless {
    self.fallback.start_foreground_task(spec)
  } else {
    Err("iOS does not support Android-style foreground services")
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn update_foreground_progress(
  self,
  id,
  progress,
) {
  if self.headless {
    self.fallback.update_foreground_progress(id, progress)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn stop_foreground_task(
  self,
  id,
) {
  if self.headless {
    self.fallback.stop_foreground_task(id)
  } else {
    false
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn schedule_periodic(
  self,
  spec,
) {
  if self.headless {
    return self.fallback.schedule_periodic(spec)
  }
  if !ios_native_active(self.headless) {
    return Err("iOS BGTaskScheduler requires UIKit runtime")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("periodic task id must not be empty")
  }
  if spec.interval_sec <= 0L {
    return Err("periodic task interval_sec must be positive")
  }
  let req = @BackgroundTasks.BGProcessingTaskRequest::new_with_identifier(
    spec.id,
  )
  req.set_requires_network_connectivity(spec.requires_network)
  req.set_requires_external_power(spec.requires_charging)
  try {
    @BackgroundTasks.BGTaskScheduler::shared_scheduler().submit_task_request(
      req.as_bgtaskrequest(),
    )
    Ok(())
  } catch {
    err => Err(err.to_string())
  }
}

///|
pub impl @caps_background.BackgroundDriver for IosBackgroundDriver with fn cancel_periodic(
  self,
  id,
) {
  if self.headless {
    return self.fallback.cancel_periodic(id)
  }
  if !ios_native_active(self.headless) {
    return false
  }
  @BackgroundTasks.BGTaskScheduler::shared_scheduler().cancel_task_request_with_identifier(
    id,
  )
  true
}

// ============================================================================
// 7. Speech (`Speech`: SFSpeechRecognizer + `AVFAudio`: AVSpeechSynthesizer)
// ============================================================================

///|
