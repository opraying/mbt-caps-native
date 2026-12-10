///|
/// visionOS PIM, Health, Print/PDF, Maps, App Links, WebView, and Video drivers
/// (split from `caps_unsupported.mbt` to stay well under the 950-line ceiling).

///|
pub struct VisionOsUnsupportedPimDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedPimDriver::new() -> VisionOsUnsupportedPimDriver {
  { _pad: (), }
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn list_calendars(
  _self,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn query_events(
  _self,
  _s,
  _e,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn upsert_event(
  _self,
  _ev,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn delete_event(
  _self,
  _id,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn search_contacts(
  _self,
  _q,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn get_contact(
  _self,
  _id,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn upsert_contact(
  _self,
  _c,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn delete_contact(
  _self,
  _id,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn list_reminders(
  _self,
  _inc,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn upsert_reminder(
  _self,
  _r,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub impl @caps_pim.PimDriver for VisionOsUnsupportedPimDriver with fn complete_reminder(
  _self,
  _id,
  _done,
) {
  Err("visionOS EventKit/Contacts driver is not yet bound")
}

///|
pub struct VisionOsUnsupportedHealthDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedHealthDriver::new() -> VisionOsUnsupportedHealthDriver {
  { _pad: (), }
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn request_permissions(
  _self,
  _kinds,
  _mode,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn query_samples(
  _self,
  _kind,
  _s,
  _e,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn write_sample(
  _self,
  _sample,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn watch_steps(
  _self,
  _cb,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn watch_activity(
  _self,
  _cb,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub impl @caps_health.HealthDriver for VisionOsUnsupportedHealthDriver with fn watch_pressure(
  _self,
  _cb,
) {
  Err("visionOS HealthKit is unavailable on this host")
}

///|
pub struct VisionOsUnsupportedPrintPdfDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedPrintPdfDriver::new() -> VisionOsUnsupportedPrintPdfDriver {
  { _pad: (), }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for VisionOsUnsupportedPrintPdfDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for VisionOsUnsupportedPrintPdfDriver with fn print_content(
  _self,
  _spec,
  _content,
) {
  @caps_print_pdf.PrintResult::Unavailable(
    "visionOS printing requires active visionOS UIWindowScene",
  )
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for VisionOsUnsupportedPrintPdfDriver with fn export_pdf(
  _self,
  _spec,
  _content,
) {
  Err("visionOS PDF export is not yet bound")
}

///|
pub struct VisionOsUnsupportedMapsDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedMapsDriver::new() -> VisionOsUnsupportedMapsDriver {
  { _pad: (), }
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn set_camera(
  _self,
  _cam,
) {
  Err("visionOS MapKit driver is not yet bound")
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn set_markers(
  _self,
  _markers,
) {
  Err("visionOS MapKit driver is not yet bound")
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn set_shapes(
  _self,
  _shapes,
) {
  Err("visionOS MapKit driver is not yet bound")
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn is_car_connected(
  _self,
) {
  false
}

///|
pub impl @caps_maps.MapsDriver for VisionOsUnsupportedMapsDriver with fn update_car_navigation(
  _self,
  _nav,
) {
  Err("CarPlay navigation is unsupported on visionOS")
}

///|
pub struct VisionOsUnsupportedLoginItemDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedLoginItemDriver::new() -> VisionOsUnsupportedLoginItemDriver {
  { _pad: (), }
}

///|
pub impl @caps_app_links.LoginItemDriver for VisionOsUnsupportedLoginItemDriver with fn is_enabled(
  _self,
  _app_id,
) {
  false
}

///|
pub impl @caps_app_links.LoginItemDriver for VisionOsUnsupportedLoginItemDriver with fn set_enabled(
  _self,
  _app_id,
  _enabled,
) {
  Err("visionOS does not support login items")
}

///|
pub struct VisionOsSingleInstanceDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsSingleInstanceDriver::new() -> VisionOsSingleInstanceDriver {
  { _pad: (), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for VisionOsSingleInstanceDriver with fn try_acquire_lock(
  _self,
  _app_id,
) {
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for VisionOsSingleInstanceDriver with fn send_to_primary(
  _self,
  _app_id,
  _payload,
) {
  Err("visionOS apps manage multiple windows via UIWindowScene")
}

///|
pub impl @caps_app_links.SingleInstanceDriver for VisionOsSingleInstanceDriver with fn release_lock(
  _self,
  _app_id,
) {
  ()
}

///|
