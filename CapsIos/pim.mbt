///|
/// Platform implementation of `opraying/caps/Pim` (`IosPimDriver`) delegating to
/// shared `@apple_common.ApplePimDriver` (`EventKit` + `Contacts` full CRUD).

///|
pub struct IosPimDriver {
  headless : Bool
  inner : @apple_common.ApplePimDriver
}

///|
pub fn IosPimDriver::new(headless~ : Bool = false) -> IosPimDriver {
  { headless, inner: @apple_common.ApplePimDriver::new(headless~), }
}

///|
pub fn IosPimDriver::calendar_authorization(self : IosPimDriver) -> String {
  self.inner.calendar_authorization()
}

///|
pub fn IosPimDriver::reminders_authorization(self : IosPimDriver) -> String {
  self.inner.reminders_authorization()
}

///|
pub fn IosPimDriver::contacts_authorization(self : IosPimDriver) -> String {
  self.inner.contacts_authorization()
}

///|
pub fn IosPimDriver::fallback(self : IosPimDriver) -> @caps_pim.MemoryPimDriver {
  self.inner.fallback()
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn list_calendars(self) {
  @caps_pim.PimDriver::list_calendars(self.inner)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn query_events(
  self,
  start_ms,
  end_ms,
) {
  @caps_pim.PimDriver::query_events(self.inner, start_ms, end_ms)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn upsert_event(self, ev) {
  @caps_pim.PimDriver::upsert_event(self.inner, ev)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn delete_event(self, id) {
  @caps_pim.PimDriver::delete_event(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  @caps_pim.PimDriver::on_calendar_changed(self.inner, cb)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn search_contacts(
  self,
  query,
) {
  @caps_pim.PimDriver::search_contacts(self.inner, query)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn get_contact(self, id) {
  @caps_pim.PimDriver::get_contact(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn upsert_contact(self, rec) {
  @caps_pim.PimDriver::upsert_contact(self.inner, rec)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn delete_contact(self, id) {
  @caps_pim.PimDriver::delete_contact(self.inner, id)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  @caps_pim.PimDriver::list_reminders(self.inner, include_completed)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn upsert_reminder(
  self,
  item,
) {
  @caps_pim.PimDriver::upsert_reminder(self.inner, item)
}

///|
pub impl @caps_pim.PimDriver for IosPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  @caps_pim.PimDriver::complete_reminder(self.inner, id, completed)
}
