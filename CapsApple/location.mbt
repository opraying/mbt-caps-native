///|
/// Shared Apple-family implementation of `opraying/caps/Location`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).

// ============================================================================
// 1. Location (`CoreLocation`: CLLocationManager / CLCircularRegion / CLGeocoder)
// ============================================================================

///|
pub struct AppleLocationDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_location.LocationDriver
  mut manager : @CoreLocation.CLLocationManager?
  mut delegate : @CoreLocation.CLLocationManagerDelegate?
  mut next_watch_id : Int32
  watches : Map[Int32, (@caps_location.Coordinates) -> Unit]
  pending_locate : Array[(Result[@caps_location.Coordinates, String]) -> Unit]
  geofence_listeners : Array[(@caps_location.GeofenceEvent) -> Unit]
  monitored_regions : Map[String, @CoreLocation.CLCircularRegion]
}

///|
pub fn AppleLocationDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleLocationDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_location.MemoryLocationDriver::new(),
    manager: None,
    delegate: None,
    next_watch_id: 1,
    watches: Map([]),
    pending_locate: [],
    geofence_listeners: [],
    monitored_regions: Map([]),
  }
}

///|
fn AppleLocationDriver::is_native_active(self : AppleLocationDriver) -> Bool {
  !self.headless && self.runtime_available
}

///|
fn AppleLocationDriver::ensure_manager(
  self : AppleLocationDriver,
) -> @CoreLocation.CLLocationManager? {
  if !self.is_native_active() {
    return None
  }
  match self.manager {
    Some(mgr) => Some(mgr)
    None => {
      let mgr = @CoreLocation.CLLocationManager::new()
      let decl = @Objc2Runtime.ClassDecl::new(
        apple_next_class_name("CapsAppleLocationDelegate"),
      ).conform("CLLocationManagerDelegate")
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_update_locations(
        decl,
        fn(_self, _mgr, arr) {
          let count = arr.count()
          if count > 0UL {
            let last = arr.object_at_index(count - 1UL)
            let loc = @CoreLocation.CLLocation::from_object(last.as_object())
            let coords = apple_coords_from_cl(loc)
            let pending = self.pending_locate.copy()
            self.pending_locate.clear()
            for cb in pending {
              cb(Ok(coords))
            }
            self.watches.each(fn(_id, cb) { cb(coords) })
          }
        },
      )
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_fail_with_error(
        decl,
        fn(_self, _mgr, err) {
          let msg = err.localized_description()
          let pending = self.pending_locate.copy()
          self.pending_locate.clear()
          for cb in pending {
            cb(Err(msg))
          }
        },
      )
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_enter_region(
        decl,
        fn(_self, _mgr, region) {
          let ev = @caps_location.GeofenceEvent::Entered(region.identifier())
          for cb in self.geofence_listeners {
            cb(ev)
          }
        },
      )
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_exit_region(
        decl,
        fn(_self, _mgr, region) {
          let ev = @caps_location.GeofenceEvent::Exited(region.identifier())
          for cb in self.geofence_listeners {
            cb(ev)
          }
        },
      )
      match decl.instance() {
        Some(obj) => {
          let del = @CoreLocation.CLLocationManagerDelegate::from_object(obj)
          mgr.set_delegate(Some(del))
          self.delegate = Some(del)
        }
        None => ()
      }
      self.manager = Some(mgr)
      Some(mgr)
    }
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  if !self.runtime_available {
    return false
  }
  @CoreLocation.CLLocationManager::location_services_enabled_cls()
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn locate(
  self,
  req,
  on_result,
) {
  if self.headless {
    self.fallback.locate(req, on_result)
    return
  }
  if !self.runtime_available {
    on_result(Err("CoreLocation runtime unavailable"))
    return
  }
  match self.ensure_manager() {
    Some(mgr) => {
      mgr.set_desired_accuracy(
        match req.precision {
          Precise => 10.0
          Approximate => 1000.0
        },
      )
      mgr.set_distance_filter(req.distance_filter_m)
      self.pending_locate.push(on_result)
      mgr.request_location()
    }
    None => on_result(Err("CLLocationManager unavailable"))
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
  if self.headless {
    return self.fallback.start_watch(req, cb)
  }
  if !self.runtime_available {
    return -1
  }
  match self.ensure_manager() {
    Some(mgr) => {
      let id = self.next_watch_id
      self.next_watch_id += 1
      self.watches.set(id, cb)
      mgr.set_desired_accuracy(
        match req.precision {
          Precise => 10.0
          Approximate => 1000.0
        },
      )
      mgr.set_distance_filter(req.distance_filter_m)
      mgr.start_updating_location()
      id
    }
    None => -1
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    self.fallback.stop_watch(id)
    return
  }
  if !self.runtime_available {
    return
  }
  ignore(self.watches.remove(id))
  if self.watches.length() == 0 {
    match self.manager {
      Some(mgr) => mgr.stop_updating_location()
      None => ()
    }
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn add_geofence(
  self,
  region,
) {
  if self.headless {
    return self.fallback.add_geofence(region)
  }
  if !self.runtime_available {
    return false
  }
  match self.ensure_manager() {
    Some(mgr) => {
      let center = @CoreLocation.CLLocationCoordinate2D::new(
        region.lat,
        region.lon,
      )
      let cl_region = @CoreLocation.CLCircularRegion::from_center(
        center,
        region.radius_m,
        region.id,
      )
      self.monitored_regions.set(region.id, cl_region)
      mgr.start_monitoring_for_region(cl_region.as_clregion())
      true
    }
    None => false
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn remove_geofence(
  self,
  id,
) {
  if self.headless {
    return self.fallback.remove_geofence(id)
  }
  if !self.runtime_available {
    return false
  }
  match self.monitored_regions.get(id) {
    Some(r) => {
      ignore(self.monitored_regions.remove(id))
      match self.manager {
        Some(mgr) => mgr.stop_monitoring_for_region(r.as_clregion())
        None => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn on_geofence(
  self,
  cb,
) {
  if self.headless {
    self.fallback.on_geofence(cb)
    return
  }
  if !self.runtime_available {
    return
  }
  self.geofence_listeners.push(cb)
}

///|
pub impl @caps_location.LocationDriver for AppleLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  on_result,
) {
  if self.headless {
    self.fallback.reverse_geocode(lat, lon, on_result)
    return
  }
  if !self.runtime_available {
    on_result(Err("CoreLocation reverse_geocode unavailable"))
    return
  }
  match
    @CoreLocation.CLLocation::alloc().bind(fn(a) {
      a.init_with_latitude_longitude(lat, lon)
    }) {
    None => on_result(Err("invalid coordinates"))
    Some(loc) => {
      let geocoder = @CoreLocation.CLGeocoder::new()
      geocoder.reverse_geocode_location(loc.as_nsobject(), fn(arr, err) {
        match err {
          Some(e) => on_result(Err(e.to_string()))
          None =>
            match arr {
              Some(items) if items.count() > 0UL => {
                let first = items.object_at_index(0UL)
                match @CoreLocation.CLPlacemark::cast(first) {
                  Some(pm) =>
                    on_result(
                      Ok({
                        name: pm.name().unwrap_or(""),
                        locality: pm.locality().unwrap_or(""),
                        region: pm.administrative_area().unwrap_or(""),
                        country: pm.country().unwrap_or(""),
                        postal_code: pm.postal_code().unwrap_or(""),
                      }),
                    )
                  None => on_result(Err("no placemark"))
                }
              }
              _ => on_result(Err("no reverse geocode result"))
            }
        }
      })
    }
  }
}

// ============================================================================
// 2. Auth (`AuthenticationServices`: OAuth / Sign in with Apple / Passkeys)
// ============================================================================

///|
