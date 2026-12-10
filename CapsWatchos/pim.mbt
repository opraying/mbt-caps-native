///|
/// Platform implementation of `opraying/caps/Pim` (WatchOsUnsupportedPimDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedPimDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedPimDriver::new() -> WatchOsUnsupportedPimDriver {
  { _unused: (), }
}

///|
pub impl @caps_pim.PimDriver for WatchOsUnsupportedPimDriver with fn list_calendars(
  _self,
) {
  Err("EventKit/Contacts PIM driver is unsupported on watchOS")
}

///|
pub impl @caps_pim.PimDriver for WatchOsUnsupportedPimDriver with fn search_contacts(
  _self,
  _query,
) {
  Err("EventKit/Contacts PIM driver is unsupported on watchOS")
}

///|
pub impl @caps_pim.PimDriver for WatchOsUnsupportedPimDriver with fn list_reminders(
  _self,
  _include_completed,
) {
  Err("EventKit/Contacts PIM driver is unsupported on watchOS")
}

///|
