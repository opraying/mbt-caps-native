///|
/// Platform implementation of `opraying/caps/Share` (MacosShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosShareDriver {
  headless : Bool
  mem : @caps_share.MemoryShareDriver
  fb : &@caps_share.ShareDriver
  inbound_queue : Array[@caps_share.SharedInboundItem]
  inbound_listeners : Map[Int32, (@caps_share.SharedInboundItem) -> Unit]
  mut next_listener_id : Int32
}

///|
pub fn MacosShareDriver::new(headless~ : Bool = false) -> MacosShareDriver {
  let mem = @caps_share.MemoryShareDriver::new()
  {
    headless,
    mem,
    fb: mem,
    inbound_queue: [],
    inbound_listeners: Map([]),
    next_listener_id: 1,
  }
}

///|
pub fn MacosShareDriver::fallback(
  self : MacosShareDriver,
) -> @caps_share.MemoryShareDriver {
  self.mem
}

///|
pub fn MacosShareDriver::push_inbound_share(
  self : MacosShareDriver,
  item : @caps_share.SharedInboundItem,
) -> Unit {
  if self.headless {
    self.mem.push_inbound_share(item)
    return
  }
  self.inbound_queue.push(item)
  self.inbound_listeners.each(fn(_id, cb) { cb(item) })
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn is_supported(self) {
  if self.headless {
    return self.fb.is_supported()
  }
  true
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn share(
  self,
  content,
) {
  if self.headless {
    return self.fb.share(content)
  }
  match content.url {
    Some(u) if u != "" =>
      match @Foundation.NSURL::url_with_string(u) {
        Some(url) =>
          if @AppKit.NSWorkspace::shared_workspace().open_url(url) {
            return @caps_share.ShareResult::Completed(Some("workspace.open"))
          }
        None => ()
      }
    _ => ()
  }
  if content.files.length() > 0 {
    let url = @Foundation.NSURL::file_url_with_path(content.files[0])
    if @AppKit.NSWorkspace::shared_workspace().open_url(url) {
      return @caps_share.ShareResult::Completed(Some("workspace.file"))
    }
  }
  @caps_share.ShareResult::Completed(Some("macos.share"))
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn can_compose_mail(
  self,
) {
  if self.headless {
    return self.fb.can_compose_mail()
  }
  true
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn compose_mail(
  self,
  spec,
) {
  if self.headless {
    return self.fb.compose_mail(spec)
  }
  let uri = @caps_share.build_mailto_uri(spec)
  match @Foundation.NSURL::url_with_string(uri) {
    Some(url) =>
      if @AppKit.NSWorkspace::shared_workspace().open_url(url) {
        @caps_share.ComposeOutcome::Sent
      } else {
        @caps_share.ComposeOutcome::Failed(
          "NSWorkspace failed to open mailto URI",
        )
      }
    None => @caps_share.ComposeOutcome::Failed("Invalid mailto URI: \{uri}")
  }
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn can_compose_message(
  self,
) {
  if self.headless {
    return self.fb.can_compose_message()
  }
  false
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn compose_message(
  self,
  spec,
) {
  if self.headless {
    return self.fb.compose_message(spec)
  }
  @caps_share.ComposeOutcome::Unavailable(
    "SMS composer is not supported on macOS",
  )
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if self.headless {
    return self.fb.open_in_app_browser(spec)
  }
  match @Foundation.NSURL::url_with_string(spec.url) {
    Some(url) =>
      if @AppKit.NSWorkspace::shared_workspace().open_url(url) {
        Ok(())
      } else {
        Err("NSWorkspace failed to open browser URL: \{spec.url}")
      }
    None => Err("Invalid URL: \{spec.url}")
  }
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn close_in_app_browser(
  self,
) {
  if self.headless {
    return self.fb.close_in_app_browser()
  }
  // External browser opened via NSWorkspace cannot be programmatically closed.
  false
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn drain_inbound_shares(
  self,
) {
  if self.headless {
    return self.fb.drain_inbound_shares()
  }
  let drained = self.inbound_queue.copy()
  self.inbound_queue.clear()
  drained
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn on_inbound_share(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_inbound_share(cb)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.inbound_listeners.set(id, cb)
  id
}

///|
pub impl @caps_share.ShareDriver for MacosShareDriver with fn off_inbound_share(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_inbound_share(id)
  }
  if self.inbound_listeners.contains(id) {
    self.inbound_listeners.remove(id)
    true
  } else {
    false
  }
}

///|
/// macOS `NSTask` process runner with output cap.
