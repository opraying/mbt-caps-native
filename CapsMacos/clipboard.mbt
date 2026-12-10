///|
/// Platform implementation of `opraying/caps/Clipboard` (MacosClipboardDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosClipboardDriver {
  headless : Bool
  fallback : @caps_clipboard.MemoryClipboardDriver
  mut last_html : String?
  mut last_markdown : String?
  mut last_rtf : String?
  mut last_files : Array[String]
}

///|
pub fn MacosClipboardDriver::new(
  headless~ : Bool = false,
) -> MacosClipboardDriver {
  {
    headless,
    fallback: @caps_clipboard.MemoryClipboardDriver::new(),
    last_html: None,
    last_markdown: None,
    last_rtf: None,
    last_files: [],
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn has_text(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_text(self.fallback)
  } else {
    @AppKit.NSPasteboard::general_pasteboard().has_text()
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn has_image(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_image(self.fallback)
  } else {
    !(@AppKit.NSPasteboard::general_pasteboard().get_rgba() is None)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn has_html(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_html(self.fallback)
  } else {
    !(self.last_html is None)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn has_files(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::has_files(self.fallback)
  } else {
    self.last_files.length() > 0
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn read_text(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_text(self.fallback)
  } else {
    @AppKit.NSPasteboard::general_pasteboard().text().unwrap_or("")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn write_text(
  self,
  s,
) {
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  self.last_files = []
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_text(self.fallback, s)
  } else {
    ignore(@AppKit.NSPasteboard::general_pasteboard().set_text(s))
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn write_concealed_text(
  self,
  s,
) {
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  self.last_files = []
  if self.headless {
    return @caps_clipboard.ClipboardDriver::write_concealed_text(
      self.fallback,
      s,
    )
  }
  let pb = @AppKit.NSPasteboard::general_pasteboard()
  let wrote = pb.set_text(s)
  if wrote {
    // Mark `org.nspasteboard.ConcealedType` so macOS clipboard history managers ignore secrets.
    ignore(
      pb.set_data(
        Some(@Foundation.NSData::data()),
        for_type="org.nspasteboard.ConcealedType",
      ),
    )
  }
  wrote
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn read_html(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_html(self.fallback)
  } else {
    match
      @AppKit.NSPasteboard::general_pasteboard().string_for_type("public.html") {
      Some(h) if h != "" => Some(h)
      _ => self.last_html
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  self.write_fidelity_tiers(text, html~)
}

///|
/// Write 3-tier fidelity clipboard representations (Plain Text / Markdown / Rich HTML & RTF)
/// onto a single `NSPasteboard` item (or headless memory fallback) with lossless plain-text fallback.
pub fn MacosClipboardDriver::write_fidelity_tiers(
  self : MacosClipboardDriver,
  plain : String,
  markdown~ : String? = None,
  html~ : String? = None,
  rtf~ : String? = None,
) -> Unit {
  let norm_md = match markdown {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  let norm_html = match html {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  let norm_rtf = match rtf {
    Some(s) if s != "" => Some(s)
    _ => None
  }
  self.last_markdown = norm_md
  self.last_html = norm_html
  self.last_rtf = norm_rtf
  self.last_files = []
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_item(
      self.fallback,
      plain,
      html=norm_html,
    )
  } else {
    let pb = @AppKit.NSPasteboard::general_pasteboard()
    ignore(pb.clear_contents())
    ignore(pb.set_string(plain, for_type="public.utf8-plain-text"))
    match norm_md {
      Some(m) =>
        ignore(pb.set_string(m, for_type="net.daringfireball.markdown"))
      None => ()
    }
    match norm_html {
      Some(h) => ignore(pb.set_string(h, for_type="public.html"))
      None => ()
    }
    match norm_rtf {
      Some(r) => ignore(pb.set_string(r, for_type="public.rtf"))
      None => ()
    }
  }
}

///|
pub fn MacosClipboardDriver::read_markdown(
  self : MacosClipboardDriver,
) -> String? {
  if self.headless {
    self.last_markdown
  } else {
    match
      @AppKit.NSPasteboard::general_pasteboard().string_for_type(
        "net.daringfireball.markdown",
      ) {
      Some(m) if m != "" => Some(m)
      _ => self.last_markdown
    }
  }
}

///|
pub fn MacosClipboardDriver::read_rtf(self : MacosClipboardDriver) -> String? {
  if self.headless {
    self.last_rtf
  } else {
    match
      @AppKit.NSPasteboard::general_pasteboard().string_for_type("public.rtf") {
      Some(r) if r != "" => Some(r)
      _ => self.last_rtf
    }
  }
}

///|
/// Read the highest available clipboard representation up to `preferred`
/// (`"html"` | `"rtf"` | `"markdown"` | `"plain"`) with lossless fallback to `"plain"`.
pub fn MacosClipboardDriver::read_best_tier(
  self : MacosClipboardDriver,
  preferred : String,
) -> (String, String) {
  let plain = @caps_clipboard.ClipboardDriver::read_text(self)
  match preferred {
    "html" =>
      match @caps_clipboard.ClipboardDriver::read_html(self) {
        Some(h) if h != "" => ("html", h)
        _ =>
          match self.read_rtf() {
            Some(r) if r != "" => ("rtf", r)
            _ =>
              match self.read_markdown() {
                Some(m) if m != "" => ("markdown", m)
                _ => ("plain", plain)
              }
          }
      }
    "rtf" =>
      match self.read_rtf() {
        Some(r) if r != "" => ("rtf", r)
        _ =>
          match @caps_clipboard.ClipboardDriver::read_html(self) {
            Some(h) if h != "" => ("html", h)
            _ =>
              match self.read_markdown() {
                Some(m) if m != "" => ("markdown", m)
                _ => ("plain", plain)
              }
          }
      }
    "markdown" =>
      match self.read_markdown() {
        Some(m) if m != "" => ("markdown", m)
        _ => ("plain", plain)
      }
    _ => ("plain", plain)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn read_image_rgba(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_image_rgba(self.fallback)
  } else {
    match @AppKit.NSPasteboard::general_pasteboard().get_rgba() {
      Some((w, h, rgba)) =>
        match @caps_clipboard.ClipboardImageRgba::new(w, h, rgba) {
          Ok(img) => Some(img)
          Err(_) => None
        }
      None => None
    }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn write_image_rgba(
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
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_image_rgba(self.fallback, img)
  } else if @AppKit.NSPasteboard::general_pasteboard().set_rgba(
      img.width,
      img.height,
      img.rgba,
    ) {
    Ok(())
  } else {
    Err("NSPasteboard set_rgba failed")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn read_files(
  self,
) {
  if self.headless {
    @caps_clipboard.ClipboardDriver::read_files(self.fallback)
  } else {
    self.last_files.copy()
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for MacosClipboardDriver with fn write_files(
  self,
  paths,
) {
  self.last_files = paths.copy()
  self.last_html = None
  self.last_markdown = None
  self.last_rtf = None
  if self.headless {
    @caps_clipboard.ClipboardDriver::write_files(self.fallback, paths)
  } else if paths.length() > 0 {
    ignore(
      @AppKit.NSPasteboard::general_pasteboard().set_text(paths.join("\n")),
    )
  }
}

///|
/// macOS Touch ID / LocalAuthentication driver (`LAContext`).
