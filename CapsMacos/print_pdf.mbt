///|
/// Platform implementation of `opraying/caps/PrintPdf` (MacosPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosPrintPdfDriver {
  headless : Bool
  mem : @caps_print_pdf.MemoryPrintPdfDriver
  fb : &@caps_print_pdf.PrintPdfDriver
  mut print_hook : ((@caps_print_pdf.PrintJobSpec, @caps_print_pdf.PrintContent) -> @caps_print_pdf.PrintResult)?
}

///|
pub fn MacosPrintPdfDriver::new(
  headless~ : Bool = false,
) -> MacosPrintPdfDriver {
  let mem = @caps_print_pdf.MemoryPrintPdfDriver::new()
  { headless, mem, fb: mem, print_hook: None, }
}

///|
fn MacosPrintPdfDriver::is_native_active(self : MacosPrintPdfDriver) -> Bool {
  macos_pd_active(self.headless)
}

///|
pub fn MacosPrintPdfDriver::fallback(
  self : MacosPrintPdfDriver,
) -> @caps_print_pdf.MemoryPrintPdfDriver {
  self.mem
}

///|
/// Installs the presenter that runs `NSPrintOperation` on the main thread.
pub fn MacosPrintPdfDriver::set_print_hook(
  self : MacosPrintPdfDriver,
  hook : ((@caps_print_pdf.PrintJobSpec, @caps_print_pdf.PrintContent) -> @caps_print_pdf.PrintResult)?,
) -> Unit {
  self.print_hook = hook
}

///|
/// Page count of `bytes` via `PDFDocument` (native) or the pure PDF inspector.
pub fn MacosPrintPdfDriver::pdf_page_count(
  self : MacosPrintPdfDriver,
  bytes : Bytes,
) -> Result[Int32, String] {
  let info = match @caps_print_pdf.inspect_pdf_bytes(bytes) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  if self.is_native_active() {
    let doc = @PDFKit.PDFDocument::alloc().init_with_data(
      @Foundation.NSData::from_bytes(bytes),
    )
    match doc {
      Some(d) => return Ok(d.page_count().to_int())
      None => ()
    }
  }
  Ok(info.page_count)
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for MacosPrintPdfDriver with fn is_available(
  self,
) {
  if self.headless {
    self.fb.is_available()
  } else if self.is_native_active() {
    @AppKit.NSPrintOperation::static_class() is Some(_)
  } else {
    false
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for MacosPrintPdfDriver with fn print_content(
  self,
  spec,
  content,
) {
  if self.headless {
    return self.fb.print_content(spec, content)
  }
  match self.print_hook {
    Some(h) if self.is_native_active() =>
      match @caps_print_pdf.validate_print_job(spec, content) {
        Some(msg) => @caps_print_pdf.PrintResult::Failed(msg)
        None => h(spec, content)
      }
    _ =>
      @caps_print_pdf.PrintResult::Unavailable(
        "macOS NSPrintOperation presenter hook is not attached",
      )
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for MacosPrintPdfDriver with fn export_pdf(
  self,
  spec,
  content,
) {
  match content {
    PdfBytes(bytes) =>
      match self.pdf_page_count(bytes) {
        Ok(_) => Ok(bytes)
        Err(e) => Err(e)
      }
    _ =>
      if self.headless {
        self.fb.export_pdf(spec, content)
      } else {
        Err("macOS PDF rendering from non-PDF content is not yet bound")
      }
  }
}

// ============================================================================
// 5. Game services (`GameKit`)
// ============================================================================

///|
