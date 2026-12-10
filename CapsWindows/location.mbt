///|
/// Platform implementation of `opraying/caps/Location` (WindowsLocationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsLocationDriver {
  priv headless : Bool
  priv fallback : @caps_location.MemoryLocationDriver
}

///|
/// Create a new `WindowsLocationDriver`.
pub fn WindowsLocationDriver::new(
  headless~ : Bool = false,
) -> WindowsLocationDriver {
  { headless, fallback: @caps_location.MemoryLocationDriver::new(), }
}

///|
/// Push a simulated or WinRT-bridged location fix into the driver.
pub fn WindowsLocationDriver::push_location(
  self : WindowsLocationDriver,
  coords : @caps_location.Coordinates,
) -> Unit {
  self.fallback.push_location(coords)
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_location.LocationDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn locate(
  self,
  req,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::locate(self.fallback, req, cb)
  } else {
    cb(Err("Windows WinRT Geolocation is not yet bound"))
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::start_watch(self.fallback, req, cb)
  } else {
    -1
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    @caps_location.LocationDriver::stop_watch(self.fallback, id)
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn add_geofence(
  self,
  region,
) {
  if self.headless {
    @caps_location.LocationDriver::add_geofence(self.fallback, region)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn remove_geofence(
  self,
  id,
) {
  if self.headless {
    @caps_location.LocationDriver::remove_geofence(self.fallback, id)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn on_geofence(
  self,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::on_geofence(self.fallback, cb)
  }
}

///|
pub impl @caps_location.LocationDriver for WindowsLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::reverse_geocode(self.fallback, lat, lon, cb)
  } else {
    cb(Err("Windows reverse geocoding is not yet bound"))
  }
}

// ---------------------------------------------------------------------------
// 3. WindowsAuthDriver
// ---------------------------------------------------------------------------

///|
/// Windows OAuth browser-launch (`@Shellapi.shell_execute` + PKCE Google OAuth URL)
/// and WebAuthn/Passkey driver. Uses `MemoryAuthDriver` ONLY when `headless == true`.
