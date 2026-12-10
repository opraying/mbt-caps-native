///|
/// Platform implementation of `opraying/caps/PrintPdf` (LinuxPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxPrintPdfDriver {
  priv headless : Bool
  priv fallback : @caps_print_pdf.MemoryPrintPdfDriver
  priv print_hook : ((
    @caps_print_pdf.PrintJobSpec,
    @caps_print_pdf.PrintContent,
  ) -> @caps_print_pdf.PrintResult)?
}

///|
pub fn LinuxPrintPdfDriver::new(
  headless~ : Bool = false,
  print_hook~ : ((@caps_print_pdf.PrintJobSpec, @caps_print_pdf.PrintContent) -> @caps_print_pdf.PrintResult)? = None,
) -> LinuxPrintPdfDriver {
  {
    headless,
    fallback: @caps_print_pdf.MemoryPrintPdfDriver::new(),
    print_hook,
  }
}

///|
pub fn LinuxPrintPdfDriver::headless(self : LinuxPrintPdfDriver) -> Bool {
  self.headless
}

///|
pub fn LinuxPrintPdfDriver::fallback(
  self : LinuxPrintPdfDriver,
) -> @caps_print_pdf.MemoryPrintPdfDriver {
  self.fallback
}

///|
fn lin_html_to_text(html : String) -> String {
  let sb = StringBuilder()
  let mut in_tag = false
  for c in html {
    if c == '<' {
      in_tag = true
    } else if c == '>' {
      in_tag = false
    } else if !in_tag {
      sb.write_char(c)
    }
  }
  let text = sb.to_string().trim().to_owned()
  if text == "" {
    html
  } else {
    text
  }
}

///|
/// Validates `spec`/`content` and renders them to PDF bytes. PDF input is
/// inspected with `@caps_print_pdf.inspect_pdf_bytes` and rejected when it is
/// encrypted; text/HTML are typeset with `build_minimal_pdf`.
fn lin_render_print_pdf(
  spec : @caps_print_pdf.PrintJobSpec,
  content : @caps_print_pdf.PrintContent,
) -> Result[Bytes, String] {
  match @caps_print_pdf.validate_print_job(spec, content) {
    Some(msg) => return Err(msg)
    None => ()
  }
  match content {
    PdfBytes(b) =>
      match @caps_print_pdf.inspect_pdf_bytes(b) {
        Ok(info) =>
          if info.is_encrypted {
            Err("encrypted PDF cannot be exported")
          } else {
            Ok(b)
          }
        Err(e) => Err(e)
      }
    PlainText(t) => Ok(@caps_print_pdf.build_minimal_pdf(spec.job_name, t))
    Html(h) =>
      Ok(@caps_print_pdf.build_minimal_pdf(spec.job_name, lin_html_to_text(h)))
    ImagePng(_) => Err("PNG-to-PDF export requires a native renderer")
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for LinuxPrintPdfDriver with fn is_available(
  self,
) {
  match self.print_hook {
    Some(_) => true
    None =>
      if self.headless {
        @caps_print_pdf.PrintPdfDriver::is_available(self.fallback)
      } else {
        false
      }
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for LinuxPrintPdfDriver with fn print_content(
  self,
  spec,
  content,
) {
  match @caps_print_pdf.validate_print_job(spec, content) {
    Some(msg) => return Failed(msg)
    None => ()
  }
  match self.print_hook {
    Some(hook) => hook(spec, content)
    None =>
      if self.headless {
        @caps_print_pdf.PrintPdfDriver::print_content(
          self.fallback,
          spec,
          content,
        )
      } else {
        Unavailable("XDG Print portal client is not installed")
      }
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for LinuxPrintPdfDriver with fn export_pdf(
  _self,
  spec,
  content,
) {
  lin_render_print_pdf(spec, content)
}

// ---------------------------------------------------------------------------
// 5. LinuxGameServicesDriver
// ---------------------------------------------------------------------------

///|
/// Linux `GameServicesDriver`. No first-party game network is bound on
/// Linux, so it is unavailable unless enabled (vendor bridge or tests).
