///|
/// Wave 4 macOS personal-device capability drivers over `opraying/objc2`:
/// - `MacosPimDriver` (`EventKit` `EKEventStore` + `Contacts` `CNContactStore`)
/// - `MacosHealthDriver` (`HealthKit` `HKHealthStore` availability + fallback)
/// - `MacosDeviceDriver` (`NSApplication` dock icon, `ScreenCaptureKit` availability,
///   volume capacity keys, install provenance, device identity, System Settings link)
/// - `MacosPrintPdfDriver` (`PDFKit` `PDFDocument` + `NSPrintOperation`)
/// - `MacosGameServicesDriver` (`GameKit` `GKLocalPlayer`)
/// - `MacosWebRtcDriver` (peer / data-channel session driver with pluggable native hooks)
/// - `MacosMapsDriver` (`MapKit` availability + marker clustering)
///
/// Every driver keeps a deterministic in-memory fallback so that `headless=true`,
/// unauthorized, or non-bundled hosts behave cleanly.

///|
fn macos_pd_active(headless : Bool) -> Bool {
  !headless
}
