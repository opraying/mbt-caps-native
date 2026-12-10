///|
/// Shared Apple-family `EventKit` (calendars, events, reminders CRUD) and
/// `Contacts` (`CNContactStore` + `CNSaveRequest` CRUD) implementation of
/// `opraying/caps/Pim` (`ApplePimDriver`).
///
/// All TCC-protected operations check `apple_has_app_bundle()` and EventKit /
/// Contacts authorization status before touching the system stores so unsigned
/// CLI tests fail honestly without triggering TCC `SIGABRT`.

///|
pub struct ApplePimDriver {
  headless : Bool
  mem : @caps_pim.MemoryPimDriver
  fb : &@caps_pim.PimDriver
  mut ek_store : @EventKit.EKEventStore?
  mut cn_store : @Contacts.CNContactStore?
  mut ek_observer : @Foundation.NSObject?
  cal_cbs : Array[() -> Unit]
}

///|
pub fn ApplePimDriver::new(headless~ : Bool = false) -> ApplePimDriver {
  let mem = @caps_pim.MemoryPimDriver::new(available=true)
  {
    headless,
    mem,
    fb: mem,
    ek_store: None,
    cn_store: None,
    ek_observer: None,
    cal_cbs: [],
  }
}

///|
pub fn ApplePimDriver::fallback(
  self : ApplePimDriver,
) -> @caps_pim.MemoryPimDriver {
  self.mem
}

///|
fn apple_pim_ek_status_name(code : Int64) -> String {
  match code {
    0L => "not_determined"
    1L => "restricted"
    2L => "denied"
    3L => "authorized"
    4L => "write_only"
    _ => "unknown"
  }
}

///|
fn apple_pim_cn_status_name(code : Int64) -> String {
  match code {
    0L => "not_determined"
    1L => "restricted"
    2L => "denied"
    3L => "authorized"
    4L => "limited"
    _ => "unknown"
  }
}

///|
pub fn ApplePimDriver::calendar_authorization(self : ApplePimDriver) -> String {
  if self.headless {
    return "headless"
  }
  if @EventKit.EKEventStore::static_class() is None {
    return "unavailable"
  }
  let st = @EventKit.EKEventStore::authorization_status_for_entity_type(
    @Objc2Runtime.enum_from_i64(0L),
  )
  apple_pim_ek_status_name(@Objc2Runtime.enum_to_i64(st))
}

///|
pub fn ApplePimDriver::reminders_authorization(self : ApplePimDriver) -> String {
  if self.headless {
    return "headless"
  }
  if @EventKit.EKEventStore::static_class() is None {
    return "unavailable"
  }
  let st = @EventKit.EKEventStore::authorization_status_for_entity_type(
    @Objc2Runtime.enum_from_i64(1L),
  )
  apple_pim_ek_status_name(@Objc2Runtime.enum_to_i64(st))
}

///|
pub fn ApplePimDriver::contacts_authorization(self : ApplePimDriver) -> String {
  if self.headless {
    return "headless"
  }
  if @Contacts.CNContactStore::static_class() is None {
    return "unavailable"
  }
  let st = @Contacts.CNContactStore::authorization_status_for_entity_type(
    @Objc2Runtime.enum_from_i64(0L),
  )
  apple_pim_cn_status_name(@Objc2Runtime.enum_to_i64(st))
}

///|
fn ApplePimDriver::ensure_ek_store(
  self : ApplePimDriver,
  entity_type : Int64,
) -> Result[@EventKit.EKEventStore, String] {
  if !apple_has_app_bundle() {
    return Err(
      "EventKit requires a signed Apple app bundle with usage description",
    )
  }
  if @EventKit.EKEventStore::static_class() is None {
    return Err("EventKit framework is unavailable")
  }
  let st = @Objc2Runtime.enum_to_i64(
    @EventKit.EKEventStore::authorization_status_for_entity_type(
      @Objc2Runtime.enum_from_i64(entity_type),
    ),
  )
  if st != 3L && st != 4L {
    return Err(
      "EventKit permission not granted (status=\{apple_pim_ek_status_name(st)})",
    )
  }
  match self.ek_store {
    Some(s) => Ok(s)
    None => {
      let s = @EventKit.EKEventStore::new()
      self.ek_store = Some(s)
      Ok(s)
    }
  }
}

///|
fn ApplePimDriver::ensure_cn_store(
  self : ApplePimDriver,
) -> Result[@Contacts.CNContactStore, String] {
  if !apple_has_app_bundle() {
    return Err(
      "Contacts requires a signed Apple app bundle with NSContactsUsageDescription",
    )
  }
  if @Contacts.CNContactStore::static_class() is None {
    return Err("Contacts framework is unavailable")
  }
  let st = @Objc2Runtime.enum_to_i64(
    @Contacts.CNContactStore::authorization_status_for_entity_type(
      @Objc2Runtime.enum_from_i64(0L),
    ),
  )
  if st != 3L && st != 4L {
    return Err(
      "Contacts permission not granted (status=\{apple_pim_cn_status_name(st)})",
    )
  }
  match self.cn_store {
    Some(s) => Ok(s)
    None => {
      let s = @Contacts.CNContactStore::new()
      self.cn_store = Some(s)
      Ok(s)
    }
  }
}

///|
fn apple_pim_ev_to_record(ev : @EventKit.EKEvent) -> @caps_pim.CalendarEvent {
  let item = ev.as_ekcalendaritem()
  let id = ev.event_identifier().unwrap_or(item.calendar_item_identifier())
  let cal_id = match item.calendar() {
    Some(c) => c.calendar_identifier()
    None => ""
  }
  let start_ms = match ev.start_date() {
    Some(d) => (d.time_interval_since1970() * 1000.0).to_int64()
    None => 0L
  }
  let end_ms = match ev.end_date() {
    Some(d) => (d.time_interval_since1970() * 1000.0).to_int64()
    None => start_ms
  }
  {
    id,
    calendar_id: cal_id,
    title: item.title().unwrap_or(""),
    notes: item.notes(),
    location: item.location(),
    start_ms,
    end_ms,
    all_day: ev.is_all_day(),
    recurrence: None,
  }
}

///|
fn apple_pim_rem_to_record(
  rem : @EventKit.EKReminder,
) -> @caps_pim.ReminderItem {
  let item = rem.as_ekcalendaritem()
  {
    id: item.calendar_item_identifier(),
    title: item.title().unwrap_or(""),
    notes: item.notes(),
    due_ms: None,
    completed: rem.is_completed(),
    priority: rem.priority().to_int(),
  }
}

///|
fn apple_pim_contact_to_record(
  c : @Contacts.CNContact,
) -> @caps_pim.ContactRecord {
  let org = c.organization_name()
  let note_str = c.note()
  {
    id: c.identifier(),
    given_name: c.given_name(),
    family_name: c.family_name(),
    organization: if org == "" {
      None
    } else {
      Some(org)
    },
    phones: [],
    emails: [],
    addresses: [],
    birthday_iso: None,
    note: if note_str == "" {
      None
    } else {
      Some(note_str)
    },
  }
}

///|
fn apple_pim_contact_fetch_keys() -> @Foundation.NSArrayOf[
  @Contacts.CNKeyDescriptor,
] {
  @Foundation.NSArrayOf::from_array(
    [
      @Contacts.CNKeyDescriptor::from_object(
        @Foundation.NSString::of("identifier").as_object(),
      ),
      @Contacts.CNKeyDescriptor::from_object(
        @Foundation.NSString::of("givenName").as_object(),
      ),
      @Contacts.CNKeyDescriptor::from_object(
        @Foundation.NSString::of("familyName").as_object(),
      ),
      @Contacts.CNKeyDescriptor::from_object(
        @Foundation.NSString::of("organizationName").as_object(),
      ),
      @Contacts.CNKeyDescriptor::from_object(
        @Foundation.NSString::of("note").as_object(),
      ),
    ][:],
  )
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn list_calendars(self) {
  if self.headless {
    return self.fb.list_calendars()
  }
  let store = match self.ensure_ek_store(0L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let cals = store.calendars_for_entity_type(@Objc2Runtime.enum_from_i64(0L))
  let def_id = match store.default_calendar_for_new_events() {
    Some(c) => c.calendar_identifier()
    None => ""
  }
  let out : Array[@caps_pim.CalendarInfo] = []
  for cal in cals.iter() {
    let cid = cal.calendar_identifier()
    out.push({
      id: cid,
      title: cal.title(),
      color_hex: None,
      read_only: !cal.allows_content_modifications(),
      is_primary: cid == def_id,
    })
  }
  Ok(out)
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn query_events(
  self,
  start_ms,
  end_ms,
) {
  if self.headless {
    return self.fb.query_events(start_ms, end_ms)
  }
  let store = match self.ensure_ek_store(0L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let sdate = @Foundation.NSDate::date_with_time_interval_since1970(
    start_ms.to_double() / 1000.0,
  )
  let edate = @Foundation.NSDate::date_with_time_interval_since1970(
    end_ms.to_double() / 1000.0,
  )
  let pred = store.predicate_for_events_with_start_date(sdate, end_date=edate)
  let evs = store.events_matching_predicate(pred)
  let out : Array[@caps_pim.CalendarEvent] = []
  for ev in evs.iter() {
    out.push(apple_pim_ev_to_record(ev))
  }
  Ok(out)
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn upsert_event(self, ev) {
  if self.headless {
    return self.fb.upsert_event(ev)
  }
  let store = match self.ensure_ek_store(0L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let existing_opt : @EventKit.EKEvent? = if ev.id.trim().to_owned() != "" {
    match
      @Objc2Runtime.msg_send_id_id(
        store.as_object(),
        @Objc2Runtime.sel_register(b"eventWithIdentifier:"),
        @Foundation.NSString::of(ev.id).as_object(),
        @Objc2Runtime.Other,
      ) {
      Some(obj) => Some(@EventKit.EKEvent::from_object(obj))
      None => None
    }
  } else {
    None
  }
  let ek_ev = match existing_opt {
    Some(e) => e
    None => @EventKit.EKEvent::event_with_event_store(store)
  }
  let item = ek_ev.as_ekcalendaritem()
  @Objc2Runtime.msg_send_void_id(
    item.as_object(),
    @Objc2Runtime.sel_register(b"setTitle:"),
    @Foundation.NSString::of(ev.title).as_object(),
  )
  item.set_notes(ev.notes.map(fn(s) { @Foundation.NSString::of(s) }))
  item.set_location(ev.location.map(fn(s) { @Foundation.NSString::of(s) }))
  ek_ev.set_start_date(
    @Foundation.NSDate::date_with_time_interval_since1970(
      ev.start_ms.to_double() / 1000.0,
    ),
  )
  ek_ev.set_end_date(
    @Foundation.NSDate::date_with_time_interval_since1970(
      ev.end_ms.to_double() / 1000.0,
    ),
  )
  ek_ev.set_all_day(ev.all_day)
  if item.calendar() is None {
    let target_cal = if ev.calendar_id != "" {
      match
        @Objc2Runtime.msg_send_id_id(
          store.as_object(),
          @Objc2Runtime.sel_register(b"calendarWithIdentifier:"),
          @Foundation.NSString::of(ev.calendar_id).as_object(),
          @Objc2Runtime.Other,
        ) {
        Some(obj) => Some(@EventKit.EKCalendar::from_object(obj))
        None => store.default_calendar_for_new_events()
      }
    } else {
      store.default_calendar_for_new_events()
    }
    match target_cal {
      Some(cal) => item.set_calendar(cal)
      None => ()
    }
  }
  try {
    store.save_event_span_commit(ek_ev, @Objc2Runtime.enum_from_i64(0L), true)
    Ok(apple_pim_ev_to_record(ek_ev))
  } catch {
    e => Err("EventKit saveEvent failed: \{e}")
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn delete_event(self, id) {
  if self.headless {
    return self.fb.delete_event(id)
  }
  let store = match self.ensure_ek_store(0L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match
    @Objc2Runtime.msg_send_id_id(
      store.as_object(),
      @Objc2Runtime.sel_register(b"eventWithIdentifier:"),
      @Foundation.NSString::of(id).as_object(),
      @Objc2Runtime.Other,
    ) {
    Some(obj) => {
      let ek_ev = @EventKit.EKEvent::from_object(obj)
      try {
        store.remove_event_span_commit(
          ek_ev,
          @Objc2Runtime.enum_from_i64(0L),
          true,
        )
        Ok(true)
      } catch {
        e => Err("EventKit removeEvent failed: \{e}")
      }
    }
    None => Ok(false)
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn on_calendar_changed(
  self,
  cb,
) {
  if self.headless {
    self.fb.on_calendar_changed(cb)
    return
  }
  self.cal_cbs.push(cb)
  if self.ek_observer is Some(_) {
    return
  }
  let obs = @Foundation.NSNotificationCenter::default_center().add_observer_for_name(
    Some(@Foundation.NSString::of("EKEventStoreChangedNotification")),
    object=None,
    queue=Some(@Foundation.NSOperationQueue::main_queue()),
    using_block=fn(_note) {
      for f in self.cal_cbs {
        f()
      }
    },
  )
  self.ek_observer = Some(obs)
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn search_contacts(
  self,
  query,
) {
  if self.headless {
    return self.fb.search_contacts(query)
  }
  let store = match self.ensure_cn_store() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  guard @Contacts.CNContact::static_class() is Some(cn_cls) else {
    return Err("CNContact class unavailable")
  }
  let pred_obj = @Objc2Runtime.msg_send_id_id_class(
    cn_cls,
    @Objc2Runtime.sel_register(b"predicateForContactsMatchingName:"),
    @Foundation.NSString::of(query).as_object(),
    @Objc2Runtime.Other,
  )
  let pred = match pred_obj {
    Some(o) => @Foundation.NSPredicate::from_object(o)
    None => return Ok([])
  }
  try {
    let arr = store.unified_contacts_matching_predicate(
      pred,
      keys_to_fetch=apple_pim_contact_fetch_keys(),
    )
    let out : Array[@caps_pim.ContactRecord] = []
    for c in arr.iter() {
      out.push(apple_pim_contact_to_record(c))
    }
    Ok(out)
  } catch {
    e => Err("Contacts search failed: \{e}")
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn get_contact(self, id) {
  if self.headless {
    return self.fb.get_contact(id)
  }
  let store = match self.ensure_cn_store() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let ids = @Foundation.NSArrayOf::from_array([@Foundation.NSString::of(id)][:])
  let pred = @Contacts.CNContact::predicate_for_contacts_with_identifiers(ids)
  try {
    let arr = store.unified_contacts_matching_predicate(
      pred,
      keys_to_fetch=apple_pim_contact_fetch_keys(),
    )
    for c in arr.iter() {
      return Ok(Some(apple_pim_contact_to_record(c)))
    }
    Ok(None)
  } catch {
    e => Err("Contacts get_contact failed: \{e}")
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn upsert_contact(
  self,
  rec,
) {
  if self.headless {
    return self.fb.upsert_contact(rec)
  }
  let store = match self.ensure_cn_store() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let mut existing_mut : @Contacts.CNMutableContact? = None
  if rec.id.trim().to_owned() != "" {
    let ids = @Foundation.NSArrayOf::from_array(
      [@Foundation.NSString::of(rec.id)][:],
    )
    let pred = @Contacts.CNContact::predicate_for_contacts_with_identifiers(ids)
    try {
      let arr = store.unified_contacts_matching_predicate(
        pred,
        keys_to_fetch=apple_pim_contact_fetch_keys(),
      )
      for c in arr.iter() {
        match
          @Objc2Runtime.msg_send_id_object(
            c.as_object(),
            @Objc2Runtime.sel_register(b"mutableCopy"),
            @Objc2Runtime.MutableCopy,
          ) {
          Some(mobj) =>
            existing_mut = Some(@Contacts.CNMutableContact::from_object(mobj))
          None => ()
        }
        break
      }
    } catch {
      _ => ()
    }
  }
  let is_update = existing_mut is Some(_)
  let mc = match existing_mut {
    Some(m) => m
    None => @Contacts.CNMutableContact::new()
  }
  @Objc2Runtime.msg_send_void_id(
    mc.as_object(),
    @Objc2Runtime.sel_register(b"setGivenName:"),
    @Foundation.NSString::of(rec.given_name).as_object(),
  )
  @Objc2Runtime.msg_send_void_id(
    mc.as_object(),
    @Objc2Runtime.sel_register(b"setFamilyName:"),
    @Foundation.NSString::of(rec.family_name).as_object(),
  )
  @Objc2Runtime.msg_send_void_id(
    mc.as_object(),
    @Objc2Runtime.sel_register(b"setOrganizationName:"),
    @Foundation.NSString::of(rec.organization.unwrap_or("")).as_object(),
  )
  @Objc2Runtime.msg_send_void_id(
    mc.as_object(),
    @Objc2Runtime.sel_register(b"setNote:"),
    @Foundation.NSString::of(rec.note.unwrap_or("")).as_object(),
  )
  let req = @Contacts.CNSaveRequest::new()
  if is_update {
    req.update_contact(mc)
  } else {
    req.add_contact(mc)
  }
  try {
    store.execute_save_request(req)
    Ok(apple_pim_contact_to_record(mc.as_cncontact()))
  } catch {
    e => Err("Contacts save failed: \{e}")
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn delete_contact(self, id) {
  if self.headless {
    return self.fb.delete_contact(id)
  }
  let store = match self.ensure_cn_store() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let ids = @Foundation.NSArrayOf::from_array([@Foundation.NSString::of(id)][:])
  let pred = @Contacts.CNContact::predicate_for_contacts_with_identifiers(ids)
  let mut target : @Contacts.CNMutableContact? = None
  try {
    let arr = store.unified_contacts_matching_predicate(
      pred,
      keys_to_fetch=apple_pim_contact_fetch_keys(),
    )
    for c in arr.iter() {
      match
        @Objc2Runtime.msg_send_id_object(
          c.as_object(),
          @Objc2Runtime.sel_register(b"mutableCopy"),
          @Objc2Runtime.MutableCopy,
        ) {
        Some(mobj) =>
          target = Some(@Contacts.CNMutableContact::from_object(mobj))
        None => ()
      }
      break
    }
  } catch {
    e => return Err("Contacts lookup failed: \{e}")
  }
  match target {
    Some(mc) => {
      let req = @Contacts.CNSaveRequest::new()
      req.delete_contact(mc)
      try {
        store.execute_save_request(req)
        Ok(true)
      } catch {
        e => Err("Contacts delete failed: \{e}")
      }
    }
    None => Ok(false)
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn list_reminders(
  self,
  include_completed,
) {
  if self.headless {
    return self.fb.list_reminders(include_completed)
  }
  let store = match self.ensure_ek_store(1L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let pred = store.predicate_for_reminders_in_calendars(None)
  let done : Ref[Bool] = { val: false, }
  let res : Ref[Result[Array[@caps_pim.ReminderItem], String]] = {
    val: Err("EventKit fetchReminders timed out"),
  }
  ignore(
    store.fetch_reminders_matching_predicate(pred, fn(arr_opt) {
      let out : Array[@caps_pim.ReminderItem] = []
      match arr_opt {
        Some(arr) =>
          for obj in arr.iter() {
            match @EventKit.EKReminder::cast(obj) {
              Some(rem) =>
                if include_completed || !rem.is_completed() {
                  out.push(apple_pim_rem_to_record(rem))
                }
              None => ()
            }
          }
        None => ()
      }
      res.val = Ok(out)
      done.val = true
    }),
  )
  let mut ticks = 0
  while !done.val && ticks < 200 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  res.val
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn upsert_reminder(
  self,
  item_rec,
) {
  if self.headless {
    return self.fb.upsert_reminder(item_rec)
  }
  let store = match self.ensure_ek_store(1L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let existing_opt : @EventKit.EKReminder? = if item_rec.id.trim().to_owned() !=
    "" {
    match
      @Objc2Runtime.msg_send_id_id(
        store.as_object(),
        @Objc2Runtime.sel_register(b"calendarItemWithIdentifier:"),
        @Foundation.NSString::of(item_rec.id).as_object(),
        @Objc2Runtime.Other,
      ) {
      Some(obj) => @EventKit.EKReminder::cast(obj)
      None => None
    }
  } else {
    None
  }
  let rem = match existing_opt {
    Some(r) => r
    None => @EventKit.EKReminder::reminder_with_event_store(store)
  }
  let cal_item = rem.as_ekcalendaritem()
  @Objc2Runtime.msg_send_void_id(
    cal_item.as_object(),
    @Objc2Runtime.sel_register(b"setTitle:"),
    @Foundation.NSString::of(item_rec.title).as_object(),
  )
  cal_item.set_notes(item_rec.notes.map(fn(s) { @Foundation.NSString::of(s) }))
  rem.set_completed(item_rec.completed)
  rem.set_priority(
    if item_rec.priority < 0 {
      0UL
    } else {
      item_rec.priority.to_uint64()
    },
  )
  if cal_item.calendar() is None {
    match store.default_calendar_for_new_reminders() {
      Some(cal) => cal_item.set_calendar(cal)
      None => ()
    }
  }
  try {
    store.save_reminder(rem, commit=true)
    Ok(apple_pim_rem_to_record(rem))
  } catch {
    e => Err("EventKit saveReminder failed: \{e}")
  }
}

///|
pub impl @caps_pim.PimDriver for ApplePimDriver with fn complete_reminder(
  self,
  id,
  completed,
) {
  if self.headless {
    return self.fb.complete_reminder(id, completed)
  }
  let store = match self.ensure_ek_store(1L) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rem = match
    @Objc2Runtime.msg_send_id_id(
      store.as_object(),
      @Objc2Runtime.sel_register(b"calendarItemWithIdentifier:"),
      @Foundation.NSString::of(id).as_object(),
      @Objc2Runtime.Other,
    ) {
    Some(obj) =>
      match @EventKit.EKReminder::cast(obj) {
        Some(r) => r
        None => return Err("reminder not found: \{id}")
      }
    None => return Err("reminder not found: \{id}")
  }
  rem.set_completed(completed)
  try {
    store.save_reminder(rem, commit=true)
    Ok(apple_pim_rem_to_record(rem))
  } catch {
    e => Err("EventKit completeReminder failed: \{e}")
  }
}
