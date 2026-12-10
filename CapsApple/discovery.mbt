///|
/// Shared Apple-family Bonjour / mDNS service discovery driver over
/// `Network.framework` (`nw_browser_create` for browsing and
/// `nw_listener_create_with_port` + `nw_advertise_descriptor_create_bonjour_service`
/// for publishing).

///|
pub struct AppleDiscoveryDriver {
  headless : Bool
  mem : @caps_discovery.MemoryDiscoveryDriver
  fb : &@caps_discovery.DiscoveryDriver
  mut next_id : Int32
  browsers : Map[String, @Network.NWBrowser]
  listeners : Map[String, @Network.NWListener]
  events : Array[@caps_discovery.DiscoveryEvent]
}

///|
pub fn AppleDiscoveryDriver::new(
  headless~ : Bool = false,
) -> AppleDiscoveryDriver {
  let mem = @caps_discovery.MemoryDiscoveryDriver::new()
  {
    headless,
    mem,
    fb: mem,
    next_id: 1,
    browsers: Map([]),
    listeners: Map([]),
    events: [],
  }
}

///|
pub fn AppleDiscoveryDriver::fallback(
  self : AppleDiscoveryDriver,
) -> @caps_discovery.MemoryDiscoveryDriver {
  self.mem
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fb.is_supported()
  }
  true
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn publish(
  self,
  record,
) {
  if self.headless {
    return self.fb.publish(record)
  }
  if record.instance_name.trim().to_owned() == "" ||
    record.service_type.trim().to_owned() == "" {
    return Err(
      "Bonjour publish requires non-empty instance_name and service_type",
    )
  }
  if record.port <= 0 || record.port > 65535 {
    return Err("Bonjour publish requires valid TCP/UDP port (1..65535)")
  }
  let listener = match
    @Network.NWListener::with_port(
      record.port.to_string(),
      @Network.NWParameters::new(),
    ) {
    Some(l) => l
    None =>
      return Err("nw_listener_create_with_port failed for port \{record.port}")
  }
  let domain_str = if record.domain.trim().to_owned() == "" {
    "local."
  } else {
    record.domain
  }
  let adv = match
    @Network.NWAdvertiseDescriptor::bonjour_service(
      Some(record.instance_name),
      record.service_type,
      domain=domain_str,
    ) {
    Some(d) => d
    None => return Err("nw_advertise_descriptor_create_bonjour_service failed")
  }
  listener.set_advertise_descriptor(Some(adv))
  listener.set_queue(@Dispatch.DispatchQueue::main())
  listener.start()
  let handle = "nw-pub-\{self.next_id}"
  self.next_id += 1
  self.listeners.set(handle, listener)
  Ok(handle)
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn unpublish(
  self,
  handle,
) {
  if self.headless {
    return self.fb.unpublish(handle)
  }
  match self.listeners.get(handle) {
    Some(l) => {
      l.cancel()
      self.listeners.remove(handle)
      true
    }
    None => false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn start_browse(
  self,
  service_type,
) {
  if self.headless {
    return self.fb.start_browse(service_type)
  }
  if service_type.trim().to_owned() == "" {
    return Err("Bonjour browse requires non-empty service_type")
  }
  let desc = @Network.NWBrowseDescriptor::bonjour_service(
    service_type,
    domain="local.",
  )
  let browser = @Network.NWBrowser::new(
    desc,
    parameters=@Network.NWParameters::new(),
  )
  browser.set_queue(@Dispatch.DispatchQueue::main())
  browser.set_browse_results_changed_handler(fn(old_res, new_res, _complete) {
    let changes = @Network.NWBrowseResult::changes(
      old_result=old_res,
      new_result=new_res,
    )
    // nw_browse_result_change_result_added = 0x02, result_removed = 0x04
    if (changes & 2UL) != 0UL {
      let ep = new_res.endpoint()
      let name = ep.bonjour_service_name()
      let stype = ep.bonjour_service_type()
      let dom = ep.bonjour_service_domain()
      self.events.push(
        @caps_discovery.DiscoveryEvent::Found(
          @caps_discovery.ServiceRecord::new(
            name,
            if stype == "" {
              service_type
            } else {
              stype
            },
            0,
            domain=if dom == "" { "local." } else { dom },
          ),
        ),
      )
    }
    if (changes & 4UL) != 0UL {
      let ep = old_res.endpoint()
      let name = ep.bonjour_service_name()
      let stype = ep.bonjour_service_type()
      self.events.push(
        @caps_discovery.DiscoveryEvent::Lost(
          name,
          if stype == "" {
            service_type
          } else {
            stype
          },
        ),
      )
    }
  })
  browser.start()
  let handle = "nw-browse-\{self.next_id}"
  self.next_id += 1
  self.browsers.set(handle, browser)
  Ok(handle)
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn stop_browse(
  self,
  handle,
) {
  if self.headless {
    return self.fb.stop_browse(handle)
  }
  match self.browsers.get(handle) {
    Some(b) => {
      b.cancel()
      self.browsers.remove(handle)
      true
    }
    None => false
  }
}

///|
pub impl @caps_discovery.DiscoveryDriver for AppleDiscoveryDriver with fn poll_events(
  self,
) {
  if self.headless {
    return self.fb.poll_events()
  }
  let out = self.events.copy()
  self.events.clear()
  out
}
