///|
/// Platform implementation of `opraying/caps/Discovery` (`MacosDiscoveryDriver`)
/// backed by shared `@apple_common.AppleDiscoveryDriver` (`Network.framework`
/// `NWBrowser` + `NWListener` Bonjour mDNS).

///|
pub struct MacosDiscoveryDriver {
  headless : Bool
  inner : @apple_common.AppleDiscoveryDriver
}

///|
pub fn MacosDiscoveryDriver::new(
  headless~ : Bool = false,
) -> MacosDiscoveryDriver {
  { headless, inner: @apple_common.AppleDiscoveryDriver::new(headless~), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn is_supported(
  self,
) {
  @caps_discovery.DiscoveryDriver::is_supported(self.inner)
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn publish(
  self,
  rec,
) {
  @caps_discovery.DiscoveryDriver::publish(self.inner, rec)
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn unpublish(
  self,
  id,
) {
  @caps_discovery.DiscoveryDriver::unpublish(self.inner, id)
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn start_browse(
  self,
  st,
) {
  @caps_discovery.DiscoveryDriver::start_browse(self.inner, st)
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn stop_browse(
  self,
  st,
) {
  @caps_discovery.DiscoveryDriver::stop_browse(self.inner, st)
}

///|
pub impl @caps_discovery.DiscoveryDriver for MacosDiscoveryDriver with fn poll_events(
  self,
) {
  @caps_discovery.DiscoveryDriver::poll_events(self.inner)
}
