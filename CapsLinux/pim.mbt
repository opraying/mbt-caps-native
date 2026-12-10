///|
/// Platform implementation of `opraying/caps/Pim` (LinuxPimDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. LinuxPimDriver
// ---------------------------------------------------------------------------

///|
/// Linux `PimDriver` (calendar events, contacts, reminders).
///
/// Backed by a deterministic in-process store (Evolution Data Server /
/// KDE Akonadi are not bound); a native store can be swapped in behind the same
/// trait.
pub struct LinuxPimDriver {
  priv headless : Bool
  priv fallback : @caps_pim.MemoryPimDriver
}

///|
/// Creates a `LinuxPimDriver`. `available` defaults to `!headless`.
pub fn LinuxPimDriver::new(
  headless~ : Bool = false,
  available~ : Bool? = None,
  calendars~ : Array[@caps_pim.CalendarInfo]? = None,
) -> LinuxPimDriver {
  let eff = match available {
    Some(a) => a
    None => !headless
  }
  {
    headless,
    fallback: @caps_pim.MemoryPimDriver::new(available=eff, calendars~),
  }
}

///|
pub fn LinuxPimDriver::headless(self : LinuxPimDriver) -> Bool {
  self.headless
}

///|
/// In-process PIM store used for simulation and tests.
pub fn LinuxPimDriver::fallback(
  self : LinuxPimDriver,
) -> @caps_pim.MemoryPimDriver {
  self.fallback
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn list_calendars(self) {
  if self.headless {
    @caps_pim.PimDriver::list_calendars(self.fallback)
  } else {
    Err("Linux PIM calendar store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn query_events(
  self,
  from_ms,
  to_ms,
) {
  if self.headless {
    @caps_pim.PimDriver::query_events(self.fallback, from_ms, to_ms)
  } else {
    Err("Linux PIM calendar store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn upsert_event(
  self,
  event,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_event(self.fallback, event)
  } else {
    Err("Linux PIM calendar store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn delete_event(self, id) {
  if self.headless {
    @caps_pim.PimDriver::delete_event(self.fallback, id)
  } else {
    Err("Linux PIM calendar store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  if self.headless {
    @caps_pim.PimDriver::on_calendar_changed(self.fallback, cb)
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn search_contacts(
  self,
  query,
) {
  if self.headless {
    @caps_pim.PimDriver::search_contacts(self.fallback, query)
  } else {
    Err("Linux PIM contacts store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn get_contact(self, id) {
  if self.headless {
    @caps_pim.PimDriver::get_contact(self.fallback, id)
  } else {
    Err("Linux PIM contacts store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn upsert_contact(
  self,
  contact,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_contact(self.fallback, contact)
  } else {
    Err("Linux PIM contacts store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn delete_contact(self, id) {
  if self.headless {
    @caps_pim.PimDriver::delete_contact(self.fallback, id)
  } else {
    Err("Linux PIM contacts store (EDS/Akonadi) is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  if self.headless {
    @caps_pim.PimDriver::list_reminders(self.fallback, include_completed)
  } else {
    Err("Linux PIM reminders store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn upsert_reminder(
  self,
  reminder,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_reminder(self.fallback, reminder)
  } else {
    Err("Linux PIM reminders store is not yet bound")
  }
}

///|
pub impl @caps_pim.PimDriver for LinuxPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  if self.headless {
    @caps_pim.PimDriver::complete_reminder(self.fallback, id, completed)
  } else {
    Err("Linux PIM reminders store is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// 2. LinuxHealthDriver
// ---------------------------------------------------------------------------

///|
/// Linux `HealthDriver`. Linux exposes no unified health store, so the
/// driver reports `is_available() == false` unless explicitly enabled (for
/// example when a vendor SDK bridge is attached or in tests).
