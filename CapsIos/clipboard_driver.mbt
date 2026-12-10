///|
/// iOS clipboard driver wrapping `IosCapBridge` (`UIPasteboard` + headless fallback)
/// so Mode 1/2 (`shell/runner`) and Mode 3 (`app_runner`) share one real driver.
pub struct IosClipboardDriver {
  caps : IosCapBridge
  mut last_html : String?
  mut last_markdown : String?
  mut last_rtf : String?
  mut last_files : Array[String]
}

///|
pub fn IosClipboardDriver::new(caps : IosCapBridge) -> IosClipboardDriver {
  {
    caps,
    last_html: None,
    last_markdown: None,
    last_rtf: None,
    last_files: [],
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn has_text(
  self,
) {
  self.caps.clipboard_read_text() != ""
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn has_image(
  self,
) {
  self.caps.clipboard_has_image()
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn has_html(
  self,
) {
  !(self.last_html is None)
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn has_files(
  self,
) {
  self.last_files.length() > 0
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn read_text(
  self,
) {
  self.caps.clipboard_read_text()
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn write_text(
  self,
  s,
) {
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  self.last_files = []
  self.caps.clipboard_write_text(s)
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn read_html(
  self,
) {
  self.last_html
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.write_fidelity_tiers(text, html~)
}

///|
/// Write 3-tier fidelity clipboard representations (Plain Text / Markdown / Rich HTML & RTF)
/// with lossless plain-text fallback on `UIPasteboard` / headless bridge.
pub fn IosClipboardDriver::write_fidelity_tiers(
  self : IosClipboardDriver,
  plain : String,
  markdown~ : String? = None,
  html~ : String? = None,
  rtf~ : String? = None,
) -> Unit {
  self.last_markdown = match markdown {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  self.last_html = match html {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  self.last_rtf = match rtf {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  self.last_files = []
  self.caps.clipboard_write_text(plain)
}

///|
pub fn IosClipboardDriver::read_markdown(self : IosClipboardDriver) -> String? {
  self.last_markdown
}

///|
pub fn IosClipboardDriver::read_rtf(self : IosClipboardDriver) -> String? {
  self.last_rtf
}

///|
/// Read the highest available clipboard representation up to `preferred`
/// (`"html"` | `"rtf"` | `"markdown"` | `"plain"`) with lossless fallback to `"plain"`.
pub fn IosClipboardDriver::read_best_tier(
  self : IosClipboardDriver,
  preferred : String,
) -> (String, String) {
  let plain = self.caps.clipboard_read_text()
  match preferred {
    "html" =>
      match self.last_html {
        Some(h) if h != "" => ("html", h)
        _ =>
          match self.last_rtf {
            Some(r) if r != "" => ("rtf", r)
            _ =>
              match self.last_markdown {
                Some(m) if m != "" => ("markdown", m)
                _ => ("plain", plain)
              }
          }
      }
    "rtf" =>
      match self.last_rtf {
        Some(r) if r != "" => ("rtf", r)
        _ =>
          match self.last_html {
            Some(h) if h != "" => ("html", h)
            _ =>
              match self.last_markdown {
                Some(m) if m != "" => ("markdown", m)
                _ => ("plain", plain)
              }
          }
      }
    "markdown" =>
      match self.last_markdown {
        Some(m) if m != "" => ("markdown", m)
        _ => ("plain", plain)
      }
    _ => ("plain", plain)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn read_image_rgba(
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
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  if img.rgba.length() > @caps_clipboard.MAX_CLIPBOARD_IMAGE_BYTES {
    return Err("clipboard image exceeds 48 MiB limit")
  }
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  self.last_files = []
  if self.caps.clipboard_write_rgba(img.width, img.height, img.rgba) {
    Ok(())
  } else {
    Err("clipboard_write_rgba failed")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn read_files(
  self,
) {
  self.last_files.copy()
}

///|
pub impl @caps_clipboard.ClipboardDriver for IosClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.last_files = paths.copy()
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  if paths.length() > 0 {
    self.caps.clipboard_write_text(paths.join("\n"))
  }
}
