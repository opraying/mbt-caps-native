///|
/// Platform implementation of `opraying/caps/Discovery` (WindowsDiscoveryDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsDiscoveryDriver {
  headless : Bool
  fallback : @caps_discovery.MemoryDiscoveryDriver
}

///|
pub fn WindowsDiscoveryDriver::new(
  headless~ : Bool = false,
) -> WindowsDiscoveryDriver {
  { headless, fallback: @caps_discovery.MemoryDiscoveryDriver::new(), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn is_supported(
  self,
) {
  self.headless
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn publish(
  self,
  rec,
) {
  if self.headless {
    @caps_discovery.DiscoveryDriver::publish(self.fallback, rec)
  } else {
    Err("Windows DNS-SD (DnsServiceRegister) discovery is not yet bound")
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn unpublish(
  self,
  id,
) {
  if self.headless {
    @caps_discovery.DiscoveryDriver::unpublish(self.fallback, id)
  } else {
    false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn start_browse(
  self,
  st,
) {
  if self.headless {
    @caps_discovery.DiscoveryDriver::start_browse(self.fallback, st)
  } else {
    Err("Windows DNS-SD (DnsServiceBrowse) discovery is not yet bound")
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn stop_browse(
  self,
  st,
) {
  if self.headless {
    @caps_discovery.DiscoveryDriver::stop_browse(self.fallback, st)
  } else {
    false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WindowsDiscoveryDriver with fn poll_events(
  self,
) {
  if self.headless {
    @caps_discovery.DiscoveryDriver::poll_events(self.fallback)
  } else {
    []
  }
}

///|
