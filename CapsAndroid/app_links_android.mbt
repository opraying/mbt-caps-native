///|
/// Honest mobile `SingleInstanceDriver` and `LoginItemDriver` for Android.
/// Android enforces task/launchMode lifecycle natively and does not expose
/// desktop-style user login items without a manifest `BOOT_COMPLETED` receiver.

///|
pub struct AndroidSingleInstanceDriver {
  priv mem : @caps_app_links.MemorySingleInstanceDriver?
  priv held : Map[String, Bool]
}

///|
pub fn AndroidSingleInstanceDriver::new(
  headless~ : Bool = false,
) -> AndroidSingleInstanceDriver {
  let mem = if headless {
    Some(@caps_app_links.MemorySingleInstanceDriver::new())
  } else {
    None
  }
  { mem, held: Map([]), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for AndroidSingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => @caps_app_links.SingleInstanceDriver::try_acquire_lock(m, app_id)
    None => {
      if self.held.get(app_id) == Some(true) {
        return false
      }
      self.held.set(app_id, true)
      true
    }
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for AndroidSingleInstanceDriver with fn send_to_primary(
  self,
  app_id,
  payload,
) {
  match self.mem {
    Some(m) =>
      @caps_app_links.SingleInstanceDriver::send_to_primary(m, app_id, payload)
    None =>
      Err(
        "Android apps use singleTask/singleTop launchMode; desktop IPC is unsupported",
      )
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for AndroidSingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => @caps_app_links.SingleInstanceDriver::release_lock(m, app_id)
    None => self.held.remove(app_id)
  }
}

///|
pub struct AndroidUnsupportedLoginItemDriver {
  priv mem : @caps_app_links.MemoryLoginItemDriver?
}

///|
pub fn AndroidUnsupportedLoginItemDriver::new(
  headless~ : Bool = false,
) -> AndroidUnsupportedLoginItemDriver {
  let mem = if headless {
    Some(@caps_app_links.MemoryLoginItemDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_app_links.LoginItemDriver for AndroidUnsupportedLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => @caps_app_links.LoginItemDriver::is_enabled(m, app_id)
    None => false
  }
}

///|
pub impl @caps_app_links.LoginItemDriver for AndroidUnsupportedLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  match self.mem {
    Some(m) => @caps_app_links.LoginItemDriver::set_enabled(m, app_id, enabled)
    None => Err("login items are unsupported on Android")
  }
}
