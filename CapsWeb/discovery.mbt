///|
/// Honest alignment: the web platform does not publish or browse host DNS-SD.

///|
pub struct WebUnsupportedDiscoveryDriver {
  _unused : Unit
}

///|
pub fn WebUnsupportedDiscoveryDriver::new() -> WebUnsupportedDiscoveryDriver {
  { _unused: (), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn publish(
  _self,
  _rec,
) {
  Err("service discovery is unavailable on the web platform")
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn unpublish(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn start_browse(
  _self,
  _service_type,
) {
  Err("service discovery is unavailable on the web platform")
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn stop_browse(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WebUnsupportedDiscoveryDriver with fn poll_events(
  _self,
) {
  []
}
