///|
/// Platform implementation of `opraying/caps/Background` (WatchOsBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsBackgroundDriver {
  mut next_task_id : Int64
  sessions : Map[Int64, @WatchKit.WKExtendedRuntimeSession]
}

///|
pub fn WatchOsBackgroundDriver::new() -> WatchOsBackgroundDriver {
  { next_task_id: 1L, sessions: Map([]), }
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn is_supported(
  _self,
) {
  is_watchkit_available() &&
  @WatchKit.WKExtendedRuntimeSession::static_class() is Some(_)
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn begin_short_task(
  self,
  _name,
) {
  if !is_watchkit_available() ||
    @WatchKit.WKExtendedRuntimeSession::static_class() is None {
    return Err("WKExtendedRuntimeSession unavailable on this host")
  }
  let sess = @WatchKit.WKExtendedRuntimeSession::session()
  sess.start()
  let id = self.next_task_id
  self.next_task_id += 1L
  self.sessions.set(id, sess)
  Ok(id)
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn end_short_task(
  self,
  id,
) {
  match self.sessions.get(id) {
    Some(sess) => {
      sess.invalidate()
      ignore(self.sessions.remove(id))
      true
    }
    None => false
  }
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn start_foreground_task(
  _self,
  _spec,
) {
  Err("Android-style foreground services are unsupported on watchOS")
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn update_foreground_progress(
  _self,
  _id,
  _progress,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn stop_foreground_task(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn schedule_periodic(
  _self,
  _spec,
) {
  if !is_watchkit_available() {
    Err("WKApplication background refresh requires watchOS runtime")
  } else {
    Err(
      "periodic background refresh must be scheduled via WKApplication.scheduleBackgroundRefresh",
    )
  }
}

///|
pub impl @caps_background.BackgroundDriver for WatchOsBackgroundDriver with fn cancel_periodic(
  _self,
  _id,
) {
  false
}

///|
