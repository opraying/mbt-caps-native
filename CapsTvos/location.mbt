///|
/// Platform implementation of `opraying/caps/Location` (TvOsLocationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsLocationDriver {
  priv headless : Bool
  priv mem : @caps_location.MemoryLocationDriver?
  priv mut manager : @CoreLocation.CLLocationManager?
  priv mut delegate : @CoreLocation.CLLocationManagerDelegate?
  priv pending_locate : Array[
    (Result[@caps_location.Coordinates, String]) -> Unit,
  ]
}

///|
pub fn TvOsLocationDriver::new(headless~ : Bool = false) -> TvOsLocationDriver {
  let mem = if headless {
    Some(@caps_location.MemoryLocationDriver::new())
  } else {
    None
  }
  { headless, mem, manager: None, delegate: None, pending_locate: [], }
}

///|
fn TvOsLocationDriver::ensure_manager(
  self : TvOsLocationDriver,
) -> @CoreLocation.CLLocationManager? {
  if self.headless {
    return None
  }
  match self.manager {
    Some(m) => {
      ignore(self.delegate)
      Some(m)
    }
    None => {
      if @CoreLocation.CLLocationManager::static_class() is None {
        return None
      }
      let mgr = @CoreLocation.CLLocationManager::new()
      let decl = @Objc2Runtime.ClassDecl::new(
        tvos_next_objc_class_name("CapsTvOsLocationDelegate"),
      ).conform("CLLocationManagerDelegate")
      let decl = @CoreLocation.CLLocationManagerDelegate::on_did_update_locations(
        decl,
        fn(_self, _mgr, arr) {
          let count = arr.count()
          if count > 0UL {
            let last = arr.object_at_index(count - 1UL)
            let loc = @CoreLocation.CLLocation::from_object(last.as_object())
            let coords = tvos_coords_from_cl(loc)
            let pending = self.pending_locate.copy()
            self.pending_locate.clear()
            for cb in pending {
              cb(Ok(coords))
            }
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
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn is_supported(
  self,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::is_supported(m)
    None => @CoreLocation.CLLocationManager::location_services_enabled_cls()
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn locate(
  self,
  req,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_location.LocationDriver::locate(m, req, on_result)
      return
    }
    None => ()
  }
  if req.background {
    on_result(
      Err(
        "tvOS CoreLocation only supports foreground single-fix requestLocation; background tracking is unavailable",
      ),
    )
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
    None => on_result(Err("CoreLocation unavailable"))
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::start_watch(m, req, cb)
    None =>
      // tvOS CoreLocation does not support continuous/background location updates.
      -1
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn stop_watch(
  self,
  id,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::stop_watch(m, id)
    None => ignore(id)
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn add_geofence(
  self,
  region,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::add_geofence(m, region)
    None => false
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn remove_geofence(
  self,
  id,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::remove_geofence(m, id)
    None => false
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn on_geofence(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_location.LocationDriver::on_geofence(m, cb)
    None => ignore(cb)
  }
}

///|
pub impl @caps_location.LocationDriver for TvOsLocationDriver with fn reverse_geocode(
  self,
  lat,
  lon,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_location.LocationDriver::reverse_geocode(m, lat, lon, on_result)
      return
    }
    None => ()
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
// 7. TvOsComplianceDriver (`DeviceCheck` + `AppTrackingTransparency`)
// ============================================================================

///|
fn tvos_att_status_to_cap(
  status : @AppTrackingTransparency.ATTrackingManagerAuthorizationStatus,
) -> @caps_compliance.TrackingAuthStatus {
  if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusNotDetermined {
    @caps_compliance.TrackingAuthStatus::NotDetermined
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusRestricted {
    @caps_compliance.TrackingAuthStatus::Restricted
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusDenied {
    @caps_compliance.TrackingAuthStatus::Denied
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusAuthorized {
    @caps_compliance.TrackingAuthStatus::Authorized
  } else {
    @caps_compliance.TrackingAuthStatus::NotApplicable
  }
}

///|
