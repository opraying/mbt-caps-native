///|
/// Android clipboard driver wrapping `AndroidCapBridge` (`ClipboardManager` +
/// headless fallback) so Mode 1/2 (`shell/runner`) and Mode 3 (`app_runner`)
/// share one real driver.
pub struct AndroidClipboardDriver {
  caps : AndroidCapBridge
  mut last_html : String?
  mut last_files : Array[String]
}

///|
pub fn AndroidClipboardDriver::new(
  caps : AndroidCapBridge,
) -> AndroidClipboardDriver {
  { caps, last_html: None, last_files: [], }
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn has_text(
  self,
) {
  self.caps.clipboard_read_text() != ""
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn has_image(
  self,
) {
  self.caps.clipboard_has_image()
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn has_html(
  self,
) {
  !(self.last_html is None)
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn has_files(
  self,
) {
  self.last_files.length() > 0
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn read_text(
  self,
) {
  self.caps.clipboard_read_text()
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn write_text(
  self,
  s,
) {
  self.last_html = None
  self.last_files = []
  self.caps.clipboard_write_text(s)
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn read_html(
  self,
) {
  self.last_html
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.last_html = html
  self.last_files = []
  self.caps.clipboard_write_text(text)
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn read_image_rgba(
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
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn write_image_rgba(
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
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn read_files(
  self,
) {
  self.last_files.copy()
}

///|
pub impl @caps_clipboard.ClipboardDriver for AndroidClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.last_files = paths.copy()
  self.last_html = None
  if paths.length() > 0 {
    self.caps.clipboard_write_text(paths.join("\n"))
  }
}
