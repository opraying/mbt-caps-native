///|
/// Platform implementation of `opraying/caps/Location` (WatchOsLocationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsLocationDriver {
  mut manager : @CoreLocation.CLLocationManager?
  mut delegate : @CoreLocation.CLLocationManagerDelegate?
  mut next_watch_id : Int32
  watches : Map[Int32, (@caps_location.Coordinates) -> Unit]
  pending_locate : Array[(Result[@caps_location.Coordinates, String]) -> Unit]
  geofence_listeners : Array[(@caps_location.GeofenceEvent) -> Unit]
  monitored_regions : Map[String, @CoreLocation.CLCircularRegion]
}

///|
pub fn WatchOsLocationDriver::new() -> WatchOsLocationDriver {
  {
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
fn WatchOsLocationDriver::ensure_manager(
  self : WatchOsLocationDriver,
) -> @CoreLocation.CLLocationManager? {
  if @CoreLocation.CLLocationManager::static_class() is None ||
    !@CoreLocation.CLLocationManager::location_services_enabled_cls() {
    return None
  }
  match self.manager {
    Some(mgr) => Some(mgr)
    None => {
      let mgr = @CoreLocation.CLLocationManager::new()
      let decl = @Objc2Runtime.ClassDecl::new(
        watchos_next_class_name("HoltWatchLocationDelegate"),
      ).conform("CLLocationManagerDelegate")
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_update_locations(
        decl,
        fn(_self, _mgr, arr) {
          let count = arr.count()
          if count > 0UL {
            let last = arr.object_at_index(count - 1UL)
            let loc = @CoreLocation.CLLocation::from_object(last.as_object())
            let coords = watchos_coords_from_cl(loc)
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
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn is_supported(
  _self,
) {
  @CoreLocation.CLLocationManager::static_class() is Some(_) &&
  @CoreLocation.CLLocationManager::location_services_enabled_cls()
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn locate(
  self,
  req,
  on_result,
) {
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
    None => on_result(Err("CoreLocation services unavailable"))
  }
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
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
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn stop_watch(
  self,
  id,
) {
  ignore(self.watches.remove(id))
  if self.watches.length() == 0 {
    match self.manager {
      Some(mgr) => mgr.stop_updating_location()
      None => ()
    }
  }
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn add_geofence(
  self,
  region,
) {
  match self.ensure_manager() {
    Some(mgr) => {
      let cl_reg = @CoreLocation.CLCircularRegion::from_center(
        @CoreLocation.CLLocationCoordinate2D::new(region.lat, region.lon),
        region.radius_m,
        region.id,
      )
      self.monitored_regions.set(region.id, cl_reg)
      mgr.start_monitoring_for_region(cl_reg.as_clregion())
      true
    }
    None => false
  }
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn remove_geofence(
  self,
  id,
) {
  match (self.manager, self.monitored_regions.get(id)) {
    (Some(mgr), Some(reg)) => {
      mgr.stop_monitoring_for_region(reg.as_clregion())
      ignore(self.monitored_regions.remove(id))
      true
    }
    _ => false
  }
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn on_geofence(
  self,
  cb,
) {
  self.geofence_listeners.push(cb)
}

///|
pub impl @caps_location.LocationDriver for WatchOsLocationDriver with fn reverse_geocode(
  _self,
  lat,
  lon,
  on_result,
) {
  if @CoreLocation.CLGeocoder::static_class() is None {
    on_result(Err("CLGeocoder unavailable"))
    return
  }
  let loc = match
    @CoreLocation.CLLocation::alloc().bind(fn(a) {
      a.init_with_latitude_longitude(lat, lon)
    }) {
    Some(l) => l
    None => {
      on_result(Err("invalid coordinates"))
      return
    }
  }
  let geocoder = @CoreLocation.CLGeocoder::new()
  geocoder.reverse_geocode_location(loc.as_nsobject(), fn(
    placemarks_opt,
    err_opt,
  ) {
    match err_opt {
      Some(err) => on_result(Err("\{err}"))
      None =>
        match placemarks_opt {
          Some(arr) if arr.count() > 0UL => {
            let pm = @CoreLocation.CLPlacemark::from_object(
              arr.object_at_index(0UL).as_object(),
            )
            on_result(
              Ok({
                name: pm.name().unwrap_or(""),
                locality: pm.locality().unwrap_or(""),
                region: pm.administrative_area().unwrap_or(""),
                country: pm.country().unwrap_or(""),
                postal_code: pm.postal_code().unwrap_or(""),
              }),
            )
          }
          _ => on_result(Err("no placemark returned by CLGeocoder"))
        }
    }
  })
}

// ============================================================================
// 6. Bluetooth (`CoreBluetooth` `CBCentralManager` — Central-only on watchOS)
// ============================================================================

///|
