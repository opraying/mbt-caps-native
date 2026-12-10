///|
/// Platform implementation of `opraying/caps/Pim` (AndroidPimDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Android calendar + contacts driver. Reads go through `ContentResolver` on
/// Android; reminders are app-local (Android has no system reminders store).
pub struct AndroidPimDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_pim.MemoryPimDriver
}

///|
pub fn AndroidPimDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidPimDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_pim.MemoryPimDriver::new(available=true),
  }
}

///|
fn AndroidPimDriver::live_ctx(
  self : AndroidPimDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
/// Bridges a `ContentObserver` calendar change notification to subscribers.
pub fn AndroidPimDriver::emit_calendar_changed(self : AndroidPimDriver) -> Unit {
  self.mem.emit_calendar_changed()
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn list_calendars(self) {
  if self.headless {
    return @caps_pim.PimDriver::list_calendars(self.mem)
  }
  match self.live_ctx() {
    None => Err("Android CalendarContract requires Android JNI runtime")
    Some(ctx) =>
      match
        pd_query(
          ctx,
          @AndroidProvider.CalendarContract_Calendars::get_content_uri(),
          None,
          None,
        ) {
        Err(e) => Err(e)
        Ok(None) => Ok([])
        Ok(Some(c)) => {
          let out : Array[@caps_pim.CalendarInfo] = []
          while c.move_to_next() {
            let id = pd_cursor_i64(c, "_id").to_string()
            let title = pd_cursor_str(c, "calendar_displayName").unwrap_or(id)
            let color = pd_cursor_i64(c, "calendar_color").to_int()
            let level = pd_cursor_i64(c, "calendar_access_level").to_int()
            let primary = pd_cursor_i64(c, "isPrimary") != 0L
            out.push(
              @caps_pim.CalendarInfo::new(
                id,
                title,
                color_hex=Some(pd_color_hex(color)),
                read_only=level < 500,
                is_primary=primary,
              ),
            )
          }
          c.close()
          Ok(out)
        }
      }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn query_events(
  self,
  start_ms,
  end_ms,
) {
  if self.headless {
    return @caps_pim.PimDriver::query_events(self.mem, start_ms, end_ms)
  }
  match self.live_ctx() {
    None => Err("Android CalendarContract requires Android JNI runtime")
    Some(ctx) => {
      let selection = "deleted = 0 AND dtstart < \{end_ms} AND (dtend IS NULL OR dtend >= \{start_ms})"
      match
        pd_query(
          ctx,
          @AndroidProvider.CalendarContract_Events::get_content_uri(),
          Some(selection),
          Some("dtstart ASC"),
        ) {
        Err(e) => Err(e)
        Ok(None) => Ok([])
        Ok(Some(c)) => {
          let out : Array[@caps_pim.CalendarEvent] = []
          while c.move_to_next() {
            let start = pd_cursor_i64(c, "dtstart")
            let end = pd_cursor_i64(c, "dtend")
            out.push(
              @caps_pim.CalendarEvent::new(
                pd_cursor_str(c, "title").unwrap_or(""),
                start,
                if end < start {
                  start
                } else {
                  end
                },
                id=pd_cursor_i64(c, "_id").to_string(),
                calendar_id=pd_cursor_i64(c, "calendar_id").to_string(),
                notes=pd_cursor_str(c, "description"),
                location=pd_cursor_str(c, "eventLocation"),
                all_day=pd_cursor_i64(c, "allDay") != 0L,
              ),
            )
          }
          c.close()
          Ok(out)
        }
      }
    }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn upsert_event(self, ev) {
  if self.headless {
    return @caps_pim.PimDriver::upsert_event(self.mem, ev)
  }
  match self.live_ctx() {
    None => Err("Android CalendarContract requires Android JNI runtime")
    Some(_) =>
      match pd_pim_write("upsert_event", ev.to_json()) {
        Ok(j) => @caps_pim.CalendarEvent::from_json(j)
        Err(e) => Err(e)
      }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn delete_event(self, id) {
  if self.headless {
    return @caps_pim.PimDriver::delete_event(self.mem, id)
  }
  match self.live_ctx() {
    None => Err("Android CalendarContract requires Android JNI runtime")
    Some(_) =>
      match pd_pim_write("delete_event", pd_id_payload(id)) {
        Ok(j) => Ok(pd_json_truthy(j))
        Err(e) => Err(e)
      }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  if self.headless {
    @caps_pim.PimDriver::on_calendar_changed(self.mem, cb)
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn search_contacts(
  self,
  query,
) {
  if self.headless {
    return @caps_pim.PimDriver::search_contacts(self.mem, query)
  }
  match self.live_ctx() {
    None => Err("Android ContactsContract requires Android JNI runtime")
    Some(ctx) => {
      let selection = "display_name LIKE '%\{pd_sql_quote(query)}%'"
      match
        pd_query(
          ctx,
          @AndroidProvider.ContactsContract_Contacts::get_content_uri(),
          Some(selection),
          Some("display_name ASC"),
        ) {
        Err(e) => Err(e)
        Ok(None) => Ok([])
        Ok(Some(c)) => {
          let out : Array[@caps_pim.ContactRecord] = []
          while c.move_to_next() {
            out.push(
              @caps_pim.ContactRecord::new(
                id=pd_cursor_i64(c, "_id").to_string(),
                given_name=pd_cursor_str(c, "display_name").unwrap_or(""),
              ),
            )
          }
          c.close()
          Ok(out)
        }
      }
    }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn get_contact(self, id) {
  if self.headless {
    return @caps_pim.PimDriver::get_contact(self.mem, id)
  }
  match self.live_ctx() {
    None => Err("Android ContactsContract requires Android JNI runtime")
    Some(ctx) => {
      if !pd_is_digits(id) {
        return Ok(None)
      }
      let found = match
        pd_query(
          ctx,
          @AndroidProvider.ContactsContract_Contacts::get_content_uri(),
          Some("_id = \{id}"),
          None,
        ) {
        Err(e) => return Err(e)
        Ok(None) => return Ok(None)
        Ok(Some(c)) => {
          let name = if c.move_to_next() {
            Some(pd_cursor_str(c, "display_name").unwrap_or(""))
          } else {
            None
          }
          c.close()
          name
        }
      }
      match found {
        None => Ok(None)
        Some(name) => {
          let phones : Array[@caps_pim.LabeledValue] = []
          match
            pd_query(
              ctx,
              @AndroidProvider.ContactsContract_CommonDataKinds_Phone::get_content_uri(),
              Some("contact_id = \{id}"),
              None,
            ) {
            Ok(Some(c)) => {
              while c.move_to_next() {
                match pd_cursor_str(c, "data1") {
                  Some(n) =>
                    phones.push(@caps_pim.LabeledValue::new("phone", n))
                  None => ()
                }
              }
              c.close()
            }
            _ => ()
          }
          Ok(Some(@caps_pim.ContactRecord::new(id~, given_name=name, phones~)))
        }
      }
    }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn upsert_contact(
  self,
  c,
) {
  if self.headless {
    return @caps_pim.PimDriver::upsert_contact(self.mem, c)
  }
  match self.live_ctx() {
    None => Err("Android ContactsContract requires Android JNI runtime")
    Some(_) =>
      match pd_pim_write("upsert_contact", c.to_json()) {
        Ok(j) => @caps_pim.ContactRecord::from_json(j)
        Err(e) => Err(e)
      }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn delete_contact(
  self,
  id,
) {
  if self.headless {
    return @caps_pim.PimDriver::delete_contact(self.mem, id)
  }
  match self.live_ctx() {
    None => Err("Android ContactsContract requires Android JNI runtime")
    Some(_) =>
      match pd_pim_write("delete_contact", pd_id_payload(id)) {
        Ok(j) => Ok(pd_json_truthy(j))
        Err(e) => Err(e)
      }
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn list_reminders(
  self,
  include_completed,
) {
  if self.headless {
    @caps_pim.PimDriver::list_reminders(self.mem, include_completed)
  } else {
    Err("Android has no native system reminders store")
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn upsert_reminder(
  self,
  item,
) {
  if self.headless {
    @caps_pim.PimDriver::upsert_reminder(self.mem, item)
  } else {
    Err("Android has no native system reminders store")
  }
}

///|
pub impl @caps_pim.PimDriver for AndroidPimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  if self.headless {
    @caps_pim.PimDriver::complete_reminder(self.mem, id, completed)
  } else {
    Err("Android has no native system reminders store")
  }
}

// ============================================================================
// 2. AndroidHealthDriver
// ============================================================================

///|
/// Health Connect / `SensorManager` data bridge installed by the app shell.
pub(all) struct AndroidHealthProvider {
  request_permissions : (
    Array[@caps_health.HealthMetricKind],
    @caps_health.HealthPermissionMode,
  ) -> Result[Bool, String]
  query_samples : (@caps_health.HealthMetricKind, Int64, Int64) -> Result[
    Array[@caps_health.HealthSample],
    String,
  ]
  write_sample : (@caps_health.HealthSample) -> Result[
    @caps_health.HealthSample,
    String,
  ]
}

///|
let android_health_provider : Ref[AndroidHealthProvider?] = { val: None, }

///|
/// Registers (or detaches with `None`) the Health Connect provider.
pub fn set_android_health_provider(provider : AndroidHealthProvider?) -> Unit {
  android_health_provider.val = provider
}

///|
/// Android step counter / barometer / Health Connect driver. Sensor streams
/// are fed in by the shell via `feed_steps` / `feed_pressure` / `feed_activity`.
