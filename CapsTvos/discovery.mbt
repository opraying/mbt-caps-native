///|
/// Platform implementation of `opraying/caps/Discovery` (TvOsUnsupportedDiscoveryDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedDiscoveryDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedDiscoveryDriver::new() -> TvOsUnsupportedDiscoveryDriver {
  { _pad: (), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn publish(
  _self,
  _rec,
) {
  Err("tvOS local service discovery publishing requires Bonjour entitlement")
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn unpublish(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn start_browse(
  _self,
  _svc,
) {
  Err("tvOS local service discovery browsing requires Bonjour entitlement")
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn stop_browse(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for TvOsUnsupportedDiscoveryDriver with fn poll_events(
  _self,
) {
  []
}

///|
