///|
/// Platform implementation of `opraying/caps/Pim` (`MacosPimDriver`) delegating to
/// shared `@apple_common.ApplePimDriver` (`EventKit` + `Contacts` full CRUD).

///|
pub struct MacosPimDriver {
  headless : Bool
  inner : @apple_common.ApplePimDriver
}

///|
pub fn MacosPimDriver::new(headless~ : Bool = false) -> MacosPimDriver {
  { headless, inner: @apple_common.ApplePimDriver::new(headless~), }
}

///|
pub fn MacosPimDriver::calendar_authorization(self : MacosPimDriver) -> String {
  self.inner.calendar_authorization()
}

///|
pub fn MacosPimDriver::reminders_authorization(self : MacosPimDriver) -> String {
  self.inner.reminders_authorization()
}

///|
pub fn MacosPimDriver::contacts_authorization(self : MacosPimDriver) -> String {
  self.inner.contacts_authorization()
}

///|
pub fn MacosPimDriver::fallback(
  self : MacosPimDriver,
) -> @caps_pim.MemoryPimDriver {
  self.inner.fallback()
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn list_calendars(self) {
  @caps_pim.PimDriver::list_calendars(self.inner)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn query_events(
  self,
  start_ms,
  end_ms,
) {
  @caps_pim.PimDriver::query_events(self.inner, start_ms, end_ms)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn upsert_event(self, ev) {
  @caps_pim.PimDriver::upsert_event(self.inner, ev)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn delete_event(self, id) {
  @caps_pim.PimDriver::delete_event(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  @caps_pim.PimDriver::on_calendar_changed(self.inner, cb)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn search_contacts(
  self,
  query,
) {
  @caps_pim.PimDriver::search_contacts(self.inner, query)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn get_contact(self, id) {
  @caps_pim.PimDriver::get_contact(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn upsert_contact(
  self,
  rec,
) {
  @caps_pim.PimDriver::upsert_contact(self.inner, rec)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn delete_contact(self, id) {
  @caps_pim.PimDriver::delete_contact(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  @caps_pim.PimDriver::list_reminders(self.inner, include_completed)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn upsert_reminder(
  self,
  item,
) {
  @caps_pim.PimDriver::upsert_reminder(self.inner, item)
}

///|
pub impl @caps_pim.PimDriver for MacosPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  @caps_pim.PimDriver::complete_reminder(self.inner, id, completed)
}
