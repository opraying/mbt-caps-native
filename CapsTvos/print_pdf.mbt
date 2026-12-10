///|
/// Platform implementation of `opraying/caps/PrintPdf` (TvOsUnsupportedPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedPrintPdfDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedPrintPdfDriver::new() -> TvOsUnsupportedPrintPdfDriver {
  { _pad: (), }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for TvOsUnsupportedPrintPdfDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for TvOsUnsupportedPrintPdfDriver with fn print_content(
  _self,
  _spec,
  _content,
) {
  @caps_print_pdf.PrintResult::Unavailable(
    "tvOS does not support AirPrint / printing",
  )
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for TvOsUnsupportedPrintPdfDriver with fn export_pdf(
  _self,
  _spec,
  _content,
) {
  Err("tvOS does not support PDF printing")
}

///|
