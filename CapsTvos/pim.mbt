///|
/// Platform implementation of `opraying/caps/Pim` (TvOsUnsupportedPimDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedPimDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedPimDriver::new() -> TvOsUnsupportedPimDriver {
  { _pad: (), }
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn list_calendars(
  _self,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn query_events(
  _self,
  _s,
  _e,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn upsert_event(
  _self,
  _ev,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn delete_event(
  _self,
  _id,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn search_contacts(
  _self,
  _q,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn get_contact(
  _self,
  _id,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn upsert_contact(
  _self,
  _c,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn delete_contact(
  _self,
  _id,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn list_reminders(
  _self,
  _include_completed,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn upsert_reminder(
  _self,
  _r,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
pub impl @caps_pim.PimDriver for TvOsUnsupportedPimDriver with fn complete_reminder(
  _self,
  _id,
  _done,
) {
  Err("tvOS does not include EventKit or Contacts")
}

///|
