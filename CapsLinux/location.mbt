///|
/// Platform implementation of `opraying/caps/Location` (LinuxLocationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxLocationDriver {
  priv headless : Bool
  priv fallback : @caps_location.MemoryLocationDriver
}

///|
/// Create a new `LinuxLocationDriver`.
pub fn LinuxLocationDriver::new(
  headless~ : Bool = false,
) -> LinuxLocationDriver {
  { headless, fallback: @caps_location.MemoryLocationDriver::new(), }
}

///|
/// Push a simulated or GeoClue2-bridged location fix into the driver.
pub fn LinuxLocationDriver::push_location(
  self : LinuxLocationDriver,
  coords : @caps_location.Coordinates,
) -> Unit {
  self.fallback.push_location(coords)
}

///|
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_location.LocationDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn locate(
  self,
  req,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::locate(self.fallback, req, cb)
  } else {
    cb(Err("Linux GeoClue2/XDG Location portal is not yet bound"))
  }
}

///|
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn start_watch(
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
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    @caps_location.LocationDriver::stop_watch(self.fallback, id)
  }
}

///|
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn add_geofence(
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
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn remove_geofence(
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
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn on_geofence(
  self,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::on_geofence(self.fallback, cb)
  }
}

///|
pub impl @caps_location.LocationDriver for LinuxLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::reverse_geocode(self.fallback, lat, lon, cb)
  } else {
    cb(Err("Linux reverse geocoding is not yet bound"))
  }
}

// ---------------------------------------------------------------------------
// 3. LinuxAuthDriver
// ---------------------------------------------------------------------------

///|
/// Linux OAuth (`Gio.AppInfo::launch_default_for_uri` + PKCE Google OAuth URL)
/// and FIDO2/Passkey driver. Uses `MemoryAuthDriver` ONLY when `headless == true`.
