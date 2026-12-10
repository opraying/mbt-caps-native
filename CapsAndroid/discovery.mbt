///|
/// Platform implementation of `opraying/caps/Discovery` (AndroidDiscoveryDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidDiscoveryDriver {
  headless : Bool
  context : @AndroidContent.Context?
  fallback : @caps_discovery.MemoryDiscoveryDriver
  priv listeners : Map[String, @AndroidNetNsd.NsdManager_DiscoveryListener]
  priv registrations : Map[
    String,
    @AndroidNetNsd.NsdManager_RegistrationListener,
  ]
  priv pending_events : Array[@caps_discovery.DiscoveryEvent]
}

///|
pub fn AndroidDiscoveryDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidDiscoveryDriver {
  {
    headless,
    context,
    fallback: @caps_discovery.MemoryDiscoveryDriver::new(),
    listeners: {},
    registrations: {},
    pending_events: [],
  }
}

///|
fn AndroidDiscoveryDriver::nsd_manager(
  self : AndroidDiscoveryDriver,
) -> @AndroidNetNsd.NsdManager? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match self.context {
    Some(ctx) =>
      match ctx.get_system_service("servicediscovery") {
        Some(obj) => @AndroidNetNsd.NsdManager::cast(obj)
        None => None
      }
    None => None
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn is_supported(
  self,
) {
  if self.headless {
    true
  } else {
    @JniRuntime.is_android() && !(self.nsd_manager() is None)
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn publish(
  self,
  rec,
) {
  if self.headless {
    return @caps_discovery.DiscoveryDriver::publish(self.fallback, rec)
  }
  match self.nsd_manager() {
    Some(nsd) => {
      let info = @AndroidNetNsd.NsdServiceInfo::new()
      info.set_service_name(rec.instance_name)
      info.set_service_type(rec.service_type)
      info.set_port(rec.port)
      for k, v in rec.txt {
        info.set_attribute(k, v)
      }
      try {
        let listener = @AndroidNetNsd.NsdManager_RegistrationListener::implement()
        nsd.register_service(
          info,
          @AndroidNetNsd.NsdManager_PROTOCOL_DNS_SD,
          listener,
        )
        let id = "\{rec.service_type}/\{rec.instance_name}"
        self.registrations[id] = listener
        Ok(id)
      } catch {
        err => Err("NsdManager.registerService failed: \{err}")
      }
    }
    None => Err("Android NsdManager is unavailable")
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn unpublish(
  self,
  id,
) {
  if self.headless {
    return @caps_discovery.DiscoveryDriver::unpublish(self.fallback, id)
  }
  match self.nsd_manager() {
    Some(nsd) =>
      match self.registrations.get(id) {
        Some(listener) => {
          nsd.unregister_service(listener)
          self.registrations.remove(id)
          true
        }
        None => false
      }
    None => false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn start_browse(
  self,
  service_type,
) {
  if self.headless {
    return @caps_discovery.DiscoveryDriver::start_browse(
      self.fallback,
      service_type,
    )
  }
  match self.nsd_manager() {
    Some(nsd) => {
      match self.listeners.get(service_type) {
        Some(old) => {
          nsd.stop_service_discovery(old)
          self.listeners.remove(service_type)
        }
        None => ()
      }
      try {
        let events = self.pending_events
        let listener = @AndroidNetNsd.NsdManager_DiscoveryListener::implement(
          on_service_found=fn(info_opt) {
            match info_opt {
              Some(info) => {
                let name = info.service_name().unwrap_or("")
                let stype = info.service_type().unwrap_or(service_type)
                let host = match info.host() {
                  Some(addr) => addr.host_address().unwrap_or("")
                  None => ""
                }
                events.push(
                  @caps_discovery.DiscoveryEvent::Found(
                    @caps_discovery.ServiceRecord::new(
                      name,
                      stype,
                      info.port(),
                      host_name=host,
                    ),
                  ),
                )
              }
              None => ()
            }
          },
          on_service_lost=fn(info_opt) {
            match info_opt {
              Some(info) => {
                let name = info.service_name().unwrap_or("")
                let stype = info.service_type().unwrap_or(service_type)
                events.push(@caps_discovery.DiscoveryEvent::Lost(name, stype))
              }
              None => ()
            }
          },
        )
        nsd.discover_services(
          service_type,
          @AndroidNetNsd.NsdManager_PROTOCOL_DNS_SD,
          listener,
        )
        self.listeners[service_type] = listener
        Ok(service_type)
      } catch {
        err => Err("NsdManager.discoverServices failed: \{err}")
      }
    }
    None => Err("Android NsdManager is unavailable")
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn stop_browse(
  self,
  service_type,
) {
  if self.headless {
    return @caps_discovery.DiscoveryDriver::stop_browse(
      self.fallback,
      service_type,
    )
  }
  match self.nsd_manager() {
    Some(nsd) =>
      match self.listeners.get(service_type) {
        Some(listener) => {
          nsd.stop_service_discovery(listener)
          self.listeners.remove(service_type)
          true
        }
        None => false
      }
    None => false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AndroidDiscoveryDriver with fn poll_events(
  self,
) {
  if self.headless {
    return @caps_discovery.DiscoveryDriver::poll_events(self.fallback)
  }
  let out : Array[@caps_discovery.DiscoveryEvent] = []
  for ev in self.pending_events {
    out.push(ev)
  }
  self.pending_events.clear()
  out
}
