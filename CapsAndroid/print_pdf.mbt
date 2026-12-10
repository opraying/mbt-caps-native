///|
/// Platform implementation of `opraying/caps/PrintPdf` (AndroidPrintPdfDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidPrintPdfDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_print_pdf.MemoryPrintPdfDriver
}

///|
pub fn AndroidPrintPdfDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidPrintPdfDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_print_pdf.MemoryPrintPdfDriver::new(),
  }
}

///|
fn AndroidPrintPdfDriver::live_ctx(
  self : AndroidPrintPdfDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
/// Parses a PDF buffer (e.g. a `PdfRenderer` source) into document info.
pub fn AndroidPrintPdfDriver::inspect_pdf(
  _self : AndroidPrintPdfDriver,
  bytes : Bytes,
) -> Result[@caps_print_pdf.PdfDocumentInfo, String] {
  @caps_print_pdf.inspect_pdf_bytes(bytes)
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for AndroidPrintPdfDriver with fn is_available(
  self,
) {
  if self.headless {
    return @caps_print_pdf.PrintPdfDriver::is_available(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) =>
      android_print_handler.val is Some(_) &&
      ctx.get_system_service(@AndroidContent.Context_PRINT_SERVICE) is Some(_)
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for AndroidPrintPdfDriver with fn print_content(
  self,
  spec,
  content,
) {
  if self.headless {
    return @caps_print_pdf.PrintPdfDriver::print_content(
      self.mem,
      spec,
      content,
    )
  }
  match self.live_ctx() {
    None =>
      @caps_print_pdf.PrintResult::Unavailable(
        "Android PrintManager requires Android JNI runtime",
      )
    Some(ctx) => {
      match @caps_print_pdf.validate_print_job(spec, content) {
        Some(err) => return @caps_print_pdf.PrintResult::Failed(err)
        None => ()
      }
      match content {
        PdfBytes(b) =>
          match @caps_print_pdf.inspect_pdf_bytes(b) {
            Err(e) => return @caps_print_pdf.PrintResult::Failed(e)
            Ok(_) => ()
          }
        _ => ()
      }
      match android_print_handler.val {
        None =>
          @caps_print_pdf.PrintResult::Unavailable(
            "print_handler_not_registered",
          )
        Some(h) => h(ctx, spec, content)
      }
    }
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for AndroidPrintPdfDriver with fn export_pdf(
  self,
  spec,
  content,
) {
  if self.headless {
    return @caps_print_pdf.PrintPdfDriver::export_pdf(self.mem, spec, content)
  }
  match @caps_print_pdf.validate_print_job(spec, content) {
    Some(err) => return Err(err)
    None => ()
  }
  match content {
    PdfBytes(b) =>
      match @caps_print_pdf.inspect_pdf_bytes(b) {
        Ok(_) => Ok(b)
        Err(e) => Err(e)
      }
    PlainText(t) => Ok(@caps_print_pdf.build_minimal_pdf(spec.job_name, t))
    _ => Err("Android PDF export for HTML/image content is not yet bound")
  }
}

// ============================================================================
// 5. AndroidGameServicesDriver
// ============================================================================

///|
/// Google Play Games Services bridge installed by the app shell.
pub(all) struct AndroidGameServicesProvider {
  authenticate : () -> Result[@caps_gameservices.GamePlayer, String]
  report_achievement : (String, Double) -> Result[
    @caps_gameservices.AchievementProgress,
    String,
  ]
  submit_score : (String, Int64) -> Result[Unit, String]
  load_scores : (
    String,
    @caps_gameservices.LeaderboardScope,
    @caps_gameservices.LeaderboardTimeSpan,
    Int32,
  ) -> Result[Array[@caps_gameservices.LeaderboardEntry], String]
  show_achievements : () -> Bool
  show_leaderboard : (String) -> Bool
}

///|
let android_game_services_provider : Ref[AndroidGameServicesProvider?] = {
  val: None,
}

///|
/// Registers (or detaches with `None`) the Play Games Services provider.
pub fn set_android_game_services_provider(
  provider : AndroidGameServicesProvider?,
) -> Unit {
  android_game_services_provider.val = provider
}

///|
