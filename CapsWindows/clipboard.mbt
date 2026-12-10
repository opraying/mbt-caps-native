///|
/// Platform implementation of `opraying/caps/Clipboard` (WindowsClipboardDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsClipboardDriver {
  headless : Bool
  fallback : @caps_clipboard.MemoryClipboardDriver
  mut last_html : String?
  mut last_files : Array[String]
}

///|
pub fn WindowsClipboardDriver::new(
  headless~ : Bool = false,
) -> WindowsClipboardDriver {
  {
    headless,
    fallback: @caps_clipboard.MemoryClipboardDriver::new(),
    last_html: None,
    last_files: [],
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn has_text(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_text(self.fallback)
  } else {
    @Winuser.clipboard_has_text()
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn has_image(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_image(self.fallback)
  } else {
    @Winuser.clipboard_has_rgba()
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn has_html(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_html(self.fallback)
  } else {
    !(self.last_html is None)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn has_files(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_files(self.fallback)
  } else {
    self.last_files.length() > 0
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn read_text(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_text(self.fallback)
  } else {
    @Winuser.clipboard_get_text().unwrap_or("") catch {
      _ => ""
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn write_text(
  self,
  s,
) {
  self.last_html = None
  self.last_files = []
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_text(self.fallback, s)
  } else {
    @Winuser.clipboard_set_text(s) catch {
      _ => ()
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn read_html(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_html(self.fallback)
  } else {
    self.last_html
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.last_html = html
  self.last_files = []
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_item(self.fallback, text, html~)
  } else {
    @Winuser.clipboard_set_text(text) catch {
      _ => ()
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn read_image_rgba(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_image_rgba(self.fallback)
  } else {
    try {
      match @Winuser.clipboard_get_rgba() {
        Some((w, h, rgba)) =>
          match @caps_clipboard.ClipboardImageRgba::new(w, h, rgba) {
            Ok(img) => Some(img)
            Err(_) => None
          }
        None => None
      }
    } catch {
      _ => None
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  if img.rgba.length() > @caps_clipboard.MAX_CLIPBOARD_IMAGE_BYTES {
    return Err("clipboard image exceeds 48 MiB limit")
  }
  self.last_html = None
  self.last_files = []
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_image_rgba(self.fallback, img)
  } else {
    try {
      @Winuser.clipboard_set_rgba(img.rgba, img.width, img.height)
      Ok(())
    } catch {
      err => Err("clipboard_set_rgba failed: \{err}")
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn read_files(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_files(self.fallback)
  } else {
    self.last_files.copy()
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WindowsClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.last_files = paths.copy()
  self.last_html = None
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_files(self.fallback, paths)
  } else if paths.length() > 0 {
    @Winuser.clipboard_set_text(paths.join("\r\n")) catch {
      _ => ()
    }
  }
}

///|
/// Windows Hello biometrics driver (`@Winbio`).
