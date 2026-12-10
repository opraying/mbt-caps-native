///|
/// Honest mobile `SingleInstanceDriver` and `LoginItemDriver` for iOS.
/// iOS enforces single-process app lifecycle natively and does not expose user
/// login items (`SMAppService`).

///|
pub struct IosSingleInstanceDriver {
  priv mem : @caps_app_links.MemorySingleInstanceDriver?
  priv held : Map[String, Bool]
}

///|
pub fn IosSingleInstanceDriver::new(
  headless~ : Bool = false,
) -> IosSingleInstanceDriver {
  let mem = if headless {
    Some(@caps_app_links.MemorySingleInstanceDriver::new())
  } else {
    None
  }
  { mem, held: Map([]), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for IosSingleInstanceDriver with fn try_acquire_lock(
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
pub impl @caps_app_links.SingleInstanceDriver for IosSingleInstanceDriver with fn send_to_primary(
  self,
  app_id,
  payload,
) {
  match self.mem {
    Some(m) =>
      @caps_app_links.SingleInstanceDriver::send_to_primary(m, app_id, payload)
    None =>
      Err("iOS apps are single-process; second-instance IPC is unsupported")
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for IosSingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => @caps_app_links.SingleInstanceDriver::release_lock(m, app_id)
    None => self.held.remove(app_id)
  }
}

///|
pub struct IosUnsupportedLoginItemDriver {
  priv mem : @caps_app_links.MemoryLoginItemDriver?
}

///|
pub fn IosUnsupportedLoginItemDriver::new(
  headless~ : Bool = false,
) -> IosUnsupportedLoginItemDriver {
  let mem = if headless {
    Some(@caps_app_links.MemoryLoginItemDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_app_links.LoginItemDriver for IosUnsupportedLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => @caps_app_links.LoginItemDriver::is_enabled(m, app_id)
    None => false
  }
}

///|
pub impl @caps_app_links.LoginItemDriver for IosUnsupportedLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  match self.mem {
    Some(m) => @caps_app_links.LoginItemDriver::set_enabled(m, app_id, enabled)
    None => Err("login items are unsupported on iOS")
  }
}
