///|
/// Platform implementation of `opraying/caps/Clipboard` (LinuxClipboardDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxClipboardDriver {
  caps : LinuxCapBridge
  mut last_html : String?
  mut last_files : Array[String]
}

///|
pub fn LinuxClipboardDriver::new(caps : LinuxCapBridge) -> LinuxClipboardDriver {
  { caps, last_html: None, last_files: [], }
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn has_text(
  self,
) {
  match @Gdk.Display::get_default() {
    Some(d) => d.clipboard().has_text()
    None => self.caps.clipboard_read_text() != ""
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn has_image(
  self,
) {
  self.caps.clipboard_has_image()
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn has_html(
  self,
) {
  !(self.last_html is None)
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn has_files(
  self,
) {
  self.last_files.length() > 0
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn read_text(
  self,
) {
  self.caps.clipboard_read_text()
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn write_text(
  self,
  s,
) {
  self.last_html = None
  self.last_files = []
  self.caps.clipboard_write_text(s)
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn read_html(
  self,
) {
  self.last_html
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.last_html = html
  self.last_files = []
  self.caps.clipboard_write_text(text)
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn read_image_rgba(
  self,
) {
  match self.caps.clipboard_read_rgba() {
    Some((w, h, rgba)) =>
      match @caps_clipboard.ClipboardImageRgba::new(w, h, rgba) {
        Ok(img) => Some(img)
        Err(_) => None
      }
    None => None
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  if img.rgba.length() > @caps_clipboard.MAX_CLIPBOARD_IMAGE_BYTES {
    return Err("clipboard image exceeds 48 MiB limit")
  }
  self.last_html = None
  self.last_files = []
  if self.caps.clipboard_write_rgba(img.width, img.height, img.rgba) {
    Ok(())
  } else {
    Err("clipboard_write_rgba failed")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn read_files(
  self,
) {
  self.last_files.copy()
}

///|
pub impl @caps_clipboard.ClipboardDriver for LinuxClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.last_files = paths.copy()
  self.last_html = None
  if paths.length() > 0 {
    self.caps.clipboard_write_text(paths.join("\n"))
  }
}

///|
/// Linux Share driver (`Gio.AppInfo::launch_default_for_uri`).
/// In headless mode (tests), delegates to `MemoryShareDriver`; in non-headless
/// desktop mode, invokes real `Gio.AppInfo::launch_default_for_uri` for `mailto:`
/// and browser URLs and returns honest `Unavailable` for mobile-only SMS composer.
