///|
/// Platform implementation of `opraying/caps/Location` (AndroidLocationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ============================================================================
// 1. AndroidLocationDriver (`@AndroidLocation.LocationManager` + `Geocoder`)
// ============================================================================

///|
pub struct AndroidLocationDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_location.MemoryLocationDriver
}

///|
pub fn AndroidLocationDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidLocationDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_location.MemoryLocationDriver::new(supported=true),
  }
}

///|
pub fn AndroidLocationDriver::push_location(
  self : AndroidLocationDriver,
  coords : @caps_location.Coordinates,
) -> Unit {
  self.mem.push_location(coords)
}

///|
pub fn AndroidLocationDriver::register_geocode(
  self : AndroidLocationDriver,
  lat : Double,
  lon : Double,
  place : @caps_location.ReverseGeocode,
  max_distance_m~ : Double = 5000.0,
) -> Unit {
  self.mem.register_geocode(lat, lon, place, max_distance_m~)
}

///|
fn AndroidLocationDriver::location_manager(
  self : AndroidLocationDriver,
) -> @AndroidLocation.LocationManager? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) =>
      match ctx.get_system_service(@AndroidContent.Context_LOCATION_SERVICE) {
        Some(svc) =>
          Some(@AndroidLocation.LocationManager::from_jobject(svc.as_jobject()))
        None => None
      }
    None => None
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_location.LocationDriver::is_supported(self.mem)
  }
  @JniRuntime.is_android() && self.location_manager() is Some(_)
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn locate(
  self,
  request,
  on_result,
) {
  if self.headless {
    @caps_location.LocationDriver::locate(self.mem, request, on_result)
    return
  }
  match self.location_manager() {
    Some(lm) => {
      let providers = match request.precision {
        @caps_location.LocationPrecision::Precise =>
          [
            @AndroidLocation.LocationManager_FUSED_PROVIDER,
            @AndroidLocation.LocationManager_GPS_PROVIDER,
            @AndroidLocation.LocationManager_NETWORK_PROVIDER,
          ]
        @caps_location.LocationPrecision::Approximate =>
          [
            @AndroidLocation.LocationManager_NETWORK_PROVIDER,
            @AndroidLocation.LocationManager_FUSED_PROVIDER,
            @AndroidLocation.LocationManager_PASSIVE_PROVIDER,
          ]
      }
      for provider in providers {
        match lm.get_last_known_location(provider) {
          Some(loc) => {
            let coords : @caps_location.Coordinates = {
              lat: loc.latitude(),
              lon: loc.longitude(),
              altitude: loc.altitude(),
              accuracy_m: loc.accuracy().to_double(),
              speed_mps: loc.speed().to_double(),
              heading_deg: loc.bearing().to_double(),
              timestamp_ms: loc.time(),
            }
            on_result(Ok(coords))
            return
          }
          None => ()
        }
      }
      on_result(Err("Android LocationManager has no last known location"))
    }
    None => on_result(Err("Android LocationManager is unavailable"))
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn start_watch(
  self,
  request,
  on_update,
) {
  if self.headless {
    @caps_location.LocationDriver::start_watch(self.mem, request, on_update)
  } else {
    -1
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn stop_watch(
  self,
  watch_id,
) {
  if self.headless {
    @caps_location.LocationDriver::stop_watch(self.mem, watch_id)
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn add_geofence(
  self,
  region,
) {
  if self.headless {
    @caps_location.LocationDriver::add_geofence(self.mem, region)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn remove_geofence(
  self,
  region_id,
) {
  if self.headless {
    @caps_location.LocationDriver::remove_geofence(self.mem, region_id)
  } else {
    false
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn on_geofence(
  self,
  cb,
) {
  if self.headless {
    @caps_location.LocationDriver::on_geofence(self.mem, cb)
  }
}

///|
pub impl @caps_location.LocationDriver for AndroidLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  on_result,
) {
  if self.headless {
    @caps_location.LocationDriver::reverse_geocode(
      self.mem,
      lat,
      lon,
      on_result,
    )
    return
  }
  if @JniRuntime.is_android() && @AndroidLocation.Geocoder::is_present() {
    match resolve_android_context(self.context, self.activity) {
      Some(ctx) => {
        let geocoder = @AndroidLocation.Geocoder::new(ctx)
        let list_opt = geocoder.get_from_location(lat, lon, 1) catch {
          _ => None
        }
        match list_opt {
          Some(list) if list.size() > 0 =>
            match list.get(0) {
              Some(addr) => {
                on_result(
                  Ok({
                    name: addr.feature_name().unwrap_or(""),
                    locality: addr.locality().unwrap_or(""),
                    region: addr.admin_area().unwrap_or(""),
                    country: addr.country_name().unwrap_or(""),
                    postal_code: addr.postal_code().unwrap_or(""),
                  }),
                )
                return
              }
              None => ()
            }
          _ => ()
        }
      }
      None => ()
    }
  }
  on_result(Err("Android Geocoder reverse geocode unavailable"))
}

// ============================================================================
// 2. AndroidAuthDriver (`@AndroidxBrowserCustomtabs` + `@AndroidCredentials`)
// ============================================================================

///|
