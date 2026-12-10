///|
/// Platform implementation of `opraying/caps/Pim` (WindowsPimDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. WindowsPimDriver
// ---------------------------------------------------------------------------

///|
/// Windows `PimDriver` (calendar events, contacts, reminders).
///
/// Backed by a deterministic in-process store (no WinRT
/// `Appointments`/`People` binding exists in `opraying/win32` yet); a native
/// store can be swapped in behind the same trait.
pub struct WindowsPimDriver {
  priv headless : Bool
  priv fallback : @caps_pim.MemoryPimDriver
}

///|
/// Creates a `WindowsPimDriver`. `available` defaults to `!headless` on a Windows desktop session.
pub fn WindowsPimDriver::new(
  headless~ : Bool = false,
  available~ : Bool? = None,
  calendars~ : Array[@caps_pim.CalendarInfo]? = None,
) -> WindowsPimDriver {
  let eff = match available {
    Some(a) => a
    None => !headless && win_desktop_supported()
  }
  {
    headless,
    fallback: @caps_pim.MemoryPimDriver::new(available=eff, calendars~),
  }
}

///|
pub fn WindowsPimDriver::headless(self : WindowsPimDriver) -> Bool {
  self.headless
}

///|
/// In-process PIM store used for simulation and tests.
pub fn WindowsPimDriver::fallback(
  self : WindowsPimDriver,
) -> @caps_pim.MemoryPimDriver {
  self.fallback
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn list_calendars(self) {
  if self.headless {
    @caps_pim.PimDriver::list_calendars(self.fallback)
  } else {
    Err("Windows WinRT Appointments/Calendar store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn query_events(
  self,
  from_ms,
  to_ms,
) {
  if self.headless {
    @caps_pim.PimDriver::query_events(self.fallback, from_ms, to_ms)
  } else {
    Err("Windows WinRT Appointments/Calendar store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn upsert_event(
  self,
  event,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_event(self.fallback, event)
  } else {
    Err("Windows WinRT Appointments/Calendar store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn delete_event(self, id) {
  if self.headless {
    @caps_pim.PimDriver::delete_event(self.fallback, id)
  } else {
    Err("Windows WinRT Appointments/Calendar store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  if self.headless {
    @caps_pim.PimDriver::on_calendar_changed(self.fallback, cb)
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn search_contacts(
  self,
  query,
) {
  if self.headless {
    @caps_pim.PimDriver::search_contacts(self.fallback, query)
  } else {
    Err("Windows WinRT Contacts/People store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn get_contact(self, id) {
  if self.headless {
    @caps_pim.PimDriver::get_contact(self.fallback, id)
  } else {
    Err("Windows WinRT Contacts/People store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn upsert_contact(
  self,
  contact,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_contact(self.fallback, contact)
  } else {
    Err("Windows WinRT Contacts/People store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn delete_contact(
  self,
  id,
) {
  if self.headless {
    @caps_pim.PimDriver::delete_contact(self.fallback, id)
  } else {
    Err("Windows WinRT Contacts/People store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  if self.headless {
    @caps_pim.PimDriver::list_reminders(self.fallback, include_completed)
  } else {
    Err("Windows reminders store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn upsert_reminder(
  self,
  reminder,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_reminder(self.fallback, reminder)
  } else {
    Err("Windows reminders store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for WindowsPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  if self.headless {
    @caps_pim.PimDriver::complete_reminder(self.fallback, id, completed)
  } else {
    Err("Windows reminders store is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// 2. WindowsHealthDriver
// ---------------------------------------------------------------------------

///|
/// Windows `HealthDriver`. Windows exposes no unified health store, so the
/// driver reports `is_available() == false` unless explicitly enabled (for
/// example when a vendor SDK bridge is attached or in tests).
