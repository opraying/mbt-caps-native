///|
/// Platform implementation of `opraying/caps/Discovery` (WatchOsUnsupportedDiscoveryDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedDiscoveryDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedDiscoveryDriver::new() -> WatchOsUnsupportedDiscoveryDriver {
  { _unused: (), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn publish(
  _self,
  _rec,
) {
  Err("mDNS service publishing is unsupported on watchOS")
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn unpublish(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn start_browse(
  _self,
  _service_type,
) {
  Err("mDNS service browsing is unsupported on watchOS")
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn stop_browse(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for WatchOsUnsupportedDiscoveryDriver with fn poll_events(
  _self,
) {
  []
}

///|
