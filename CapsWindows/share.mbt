///|
/// Platform implementation of `opraying/caps/Share` (WindowsShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsShareDriver {
  headless : Bool
  hwnd_provider : () -> UInt64
  priv fallback : @caps_share.MemoryShareDriver
}

///|
pub fn WindowsShareDriver::new(
  headless~ : Bool = false,
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
) -> WindowsShareDriver {
  { headless, hwnd_provider, fallback: @caps_share.MemoryShareDriver::new(), }
}

///|
fn encode_utf16le_z(s : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp <= 0xFFFF {
      out.push((cp & 0xFF).to_byte())
      out.push(((cp >> 8) & 0xFF).to_byte())
    }
  }
  out.push(b'\x00')
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn is_supported(
  self,
) {
  !self.headless
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn share(
  self,
  content,
) {
  if self.headless {
    return @caps_share.ShareResult::Completed(Some("win32-headless"))
  }
  let target = match content.url {
    Some(u) if u != "" => u
    _ => if content.files.length() > 0 { content.files[0] } else { "" }
  }
  if target == "" {
    return @caps_share.ShareResult::Completed(Some("win32.share"))
  }
  let hwnd = (self.hwnd_provider)()
  match
    @Shellapi.try_shell_execute_w(
      hwnd,
      encode_utf16le_z("open"),
      encode_utf16le_z(target),
      b"\x00\x00",
      b"\x00\x00",
      1,
    ) {
    Ok(_) => @caps_share.ShareResult::Completed(Some("shell.execute"))
    Err(e) => @caps_share.ShareResult::Failed("\{e}")
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn can_compose_mail(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::can_compose_mail(self.fallback)
  } else {
    win_desktop_supported()
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn compose_mail(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_mail(self.fallback, spec)
  }
  if !win_desktop_supported() {
    return @caps_share.ComposeOutcome::Unavailable(
      "Windows mail composer requires a Windows desktop host",
    )
  }
  let uri = @caps_share.build_mailto_uri(spec)
  let code = @Shellapi.shell_execute(
    uri,
    @Winuser.SW_SHOWNORMAL,
    hwnd=(self.hwnd_provider)(),
    operation="open",
  )
  if code > 32UL {
    @caps_share.ComposeOutcome::Sent
  } else {
    @caps_share.ComposeOutcome::Failed(
      "ShellExecuteW(mailto) failed with code \{code}",
    )
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn can_compose_message(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::can_compose_message(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn compose_message(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_message(self.fallback, spec)
  }
  ignore(spec)
  @caps_share.ComposeOutcome::Unavailable(
    "SMS composer is not supported on Windows",
  )
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::open_in_app_browser(self.fallback, spec)
  }
  if !(spec.url.has_prefix("https://") || spec.url.has_prefix("http://")) {
    return Err("browser url must start with http:// or https://")
  }
  if !win_desktop_supported() {
    return Err("Windows browser launch requires a Windows desktop host")
  }
  let code = @Shellapi.shell_execute(
    spec.url,
    @Winuser.SW_SHOWNORMAL,
    hwnd=(self.hwnd_provider)(),
    operation="open",
  )
  if code > 32UL {
    Ok(())
  } else {
    Err("ShellExecuteW(browser) failed with code \{code}")
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn close_in_app_browser(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::close_in_app_browser(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn drain_inbound_shares(
  self,
) {
  if self.headless {
    @caps_share.ShareDriver::drain_inbound_shares(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn on_inbound_share(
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
pub impl @caps_share.ShareDriver for WindowsShareDriver with fn off_inbound_share(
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
