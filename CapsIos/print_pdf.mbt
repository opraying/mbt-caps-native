///|
/// Platform implementation of `opraying/caps/PrintPdf` (IosPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosPrintPdfDriver {
  headless : Bool
  mem : @caps_print_pdf.MemoryPrintPdfDriver
  fb : &@caps_print_pdf.PrintPdfDriver
  mut print_hook : ((@caps_print_pdf.PrintJobSpec, @caps_print_pdf.PrintContent) -> @caps_print_pdf.PrintResult)?
}

///|
pub fn IosPrintPdfDriver::new(headless~ : Bool = false) -> IosPrintPdfDriver {
  let mem = @caps_print_pdf.MemoryPrintPdfDriver::new()
  { headless, mem, fb: mem, print_hook: None, }
}

///|
fn IosPrintPdfDriver::is_native_active(self : IosPrintPdfDriver) -> Bool {
  ios_native_active(self.headless)
}

///|
pub fn IosPrintPdfDriver::fallback(
  self : IosPrintPdfDriver,
) -> @caps_print_pdf.MemoryPrintPdfDriver {
  self.mem
}

///|
/// Installs the presenter that runs `UIPrintInteractionController` on the UI thread.
pub fn IosPrintPdfDriver::set_print_hook(
  self : IosPrintPdfDriver,
  hook : ((@caps_print_pdf.PrintJobSpec, @caps_print_pdf.PrintContent) -> @caps_print_pdf.PrintResult)?,
) -> Unit {
  self.print_hook = hook
}

///|
/// Page count of `bytes` via `PDFDocument` (native) or the pure PDF inspector.
pub fn IosPrintPdfDriver::pdf_page_count(
  self : IosPrintPdfDriver,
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
pub impl @caps_print_pdf.PrintPdfDriver for IosPrintPdfDriver with fn is_available(
  self,
) {
  if self.headless {
    self.fb.is_available()
  } else if self.is_native_active() {
    @UIKit.UIPrintInteractionController::is_printing_available()
  } else {
    false
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for IosPrintPdfDriver with fn print_content(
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
        "iOS UIPrintInteractionController presenter hook is not attached",
      )
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for IosPrintPdfDriver with fn export_pdf(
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
        Err("iOS PDF rendering from non-PDF content is not yet bound")
      }
  }
}

// ============================================================================
// 5. Game services (`GameKit`)
// ============================================================================

///|
