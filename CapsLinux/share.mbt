///|
/// Platform implementation of `opraying/caps/Share` (LinuxShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxShareDriver {
  headless : Bool
  priv fallback : @caps_share.MemoryShareDriver
}

///|
pub fn LinuxShareDriver::new(headless~ : Bool = false) -> LinuxShareDriver {
  { headless, fallback: @caps_share.MemoryShareDriver::new(), }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn share(
  self,
  content,
) {
  if self.headless {
    return @caps_share.ShareResult::Completed(Some("linux-headless"))
  }
  let target = match content.url {
    Some(u) if u != "" => u
    _ =>
      if content.files.length() > 0 {
        "file://" + content.files[0]
      } else {
        ""
      }
  }
  if target == "" {
    return @caps_share.ShareResult::Completed(Some("linux.share"))
  }
  try {
    if @Gio.AppInfo::launch_default_for_uri(target) {
      @caps_share.ShareResult::Completed(Some("gio.launch"))
    } else {
      @caps_share.ShareResult::Failed("launch_default_for_uri returned false")
    }
  } catch {
    err => @caps_share.ShareResult::Failed("\{err}")
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn can_compose_mail(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::can_compose_mail(self.fallback)
  } else {
    linux_ecosystem_native_host()
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn compose_mail(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_mail(self.fallback, spec)
  }
  if !linux_ecosystem_native_host() {
    return @caps_share.ComposeOutcome::Unavailable(
      "Linux mail composer requires a Linux desktop host",
    )
  }
  let uri = @caps_share.build_mailto_uri(spec)
  try {
    if @Gio.AppInfo::launch_default_for_uri(uri) {
      @caps_share.ComposeOutcome::Sent
    } else {
      @caps_share.ComposeOutcome::Failed(
        "Gio.AppInfo::launch_default_for_uri(mailto) returned false",
      )
    }
  } catch {
    err => @caps_share.ComposeOutcome::Failed("\{err}")
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn can_compose_message(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::can_compose_message(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn compose_message(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_message(self.fallback, spec)
  }
  ignore(spec)
  @caps_share.ComposeOutcome::Unavailable(
    "SMS composer is not supported on Linux",
  )
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::open_in_app_browser(self.fallback, spec)
  }
  if !(spec.url.has_prefix("https://") || spec.url.has_prefix("http://")) {
    return Err("browser url must start with http:// or https://")
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux browser launch requires a Linux desktop host")
  }
  try {
    if @Gio.AppInfo::launch_default_for_uri(spec.url) {
      Ok(())
    } else {
      Err("Gio.AppInfo::launch_default_for_uri returned false")
    }
  } catch {
    err => Err("\{err}")
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn close_in_app_browser(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::close_in_app_browser(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn drain_inbound_shares(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::drain_inbound_shares(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn on_inbound_share(
  self,
  cb,
) {
  if self.headless {
    @caps_share.ShareDriver::on_inbound_share(self.fallback, cb)
  } else {
    -1
  }
}

///|
pub impl @caps_share.ShareDriver for LinuxShareDriver with fn off_inbound_share(
  self,
  id,
) {
  if self.headless {
    @caps_share.ShareDriver::off_inbound_share(self.fallback, id)
  } else {
    false
  }
}

///|
/// Linux `@Gio.ProxyResolver` driver.
