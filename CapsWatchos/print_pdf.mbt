///|
/// Platform implementation of `opraying/caps/PrintPdf` (WatchOsUnsupportedPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedPrintPdfDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedPrintPdfDriver::new() -> WatchOsUnsupportedPrintPdfDriver {
  { _unused: (), }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WatchOsUnsupportedPrintPdfDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WatchOsUnsupportedPrintPdfDriver with fn print_content(
  _self,
  _spec,
  _content,
) {
  @caps_print_pdf.PrintResult::Unavailable(
    "Printing and PDFKit are unsupported on watchOS",
  )
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WatchOsUnsupportedPrintPdfDriver with fn export_pdf(
  _self,
  _spec,
  _content,
) {
  Err("Printing and PDFKit are unsupported on watchOS")
}

///|
