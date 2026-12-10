///|
/// Android Wave-4 personal-device drivers over `opraying/jni`, with deterministic
/// headless / non-Android fallbacks backed by the portable `Memory*Driver`s:
/// 1. `AndroidPimDriver` (`@caps_pim.PimDriver`): `CalendarContract` / `ContactsContract`
///    read paths through `ContentResolver`; writes through a pluggable hook.
/// 2. `AndroidHealthDriver` (`@caps_health.HealthDriver`): step-counter / barometer
///    sensor feature probing + Health Connect pluggable provider.
/// 3. `AndroidDeviceDriver` (`@caps_device.DeviceDriver`): launcher alias icons,
///    window brightness, orientation lock stack, `StatFs`, install provenance,
///    identity and app settings.
/// 4. `AndroidPrintPdfDriver` (`@caps_print_pdf.PrintPdfDriver`): `PrintManager`
///    pluggable handler + pure PDF inspection.
/// 5. `AndroidGameServicesDriver` (`@caps_gameservices.GameServicesDriver`):
///    Play Games Services pluggable provider.
/// 6. `AndroidWebRtcDriver` (`@caps_webrtc.WebRtcDriver`): peer / data-channel
///    session driver with a pluggable native signaling hook.
/// 7. `AndroidMapsDriver` (`@caps_maps.MapsDriver`): Maps / Android Auto state and
///    marker clustering.

// ============================================================================
// Shared helpers
// ============================================================================

///|
/// True when JNI calls may be attempted (not headless and running on Android).
fn pd_live(headless : Bool) -> Bool {
  !headless && @JniRuntime.is_android()
}

///|
fn pd_has_feature(ctx : @AndroidContent.Context, feature : String) -> Bool {
  let pm = @AndroidContentPm.PackageManager::from_jobject(ctx.package_manager())
  let has = pm.has_system_feature(feature)
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  has
}

///|
fn pd_cursor_str(c : @AndroidDatabase.Cursor, col : String) -> String? {
  let i = c.get_column_index(col)
  if i < 0 {
    None
  } else {
    c.get_string(i)
  }
}

///|
fn pd_cursor_i64(c : @AndroidDatabase.Cursor, col : String) -> Int64 {
  let i = c.get_column_index(col)
  if i < 0 {
    0L
  } else {
    c.get_long(i)
  }
}

///|
fn pd_hex_digit(v : Int32) -> String {
  let i = v & 15
  "0123456789abcdef"[i:i + 1].to_owned()
}

///|
/// Formats an ARGB / RGB integer as `#rrggbb`.
fn pd_color_hex(argb : Int32) -> String {
  let mut out = "#"
  let mut shift = 20
  while shift >= 0 {
    out = out + pd_hex_digit((argb >> shift) & 15)
    shift = shift - 4
  }
  out
}

///|
fn pd_is_digits(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for c in s {
    if c < '0' || c > '9' {
      return false
    }
  }
  true
}

///|
fn pd_sql_quote(s : String) -> String {
  s.replace_all(old="'", new="''")
}

///|
fn pd_query(
  ctx : @AndroidContent.Context,
  uri : @AndroidNet.Uri?,
  selection : String?,
  sort_order : String?,
) -> Result[@AndroidDatabase.Cursor?, String] {
  let u = match uri {
    Some(u) => u
    None => return Err("content_uri_unavailable")
  }
  let raw = ctx.content_resolver().query(u, None, selection, None, sort_order)
  @JniRuntime.check_jni() catch {
    _ => return Err("content_resolver_query_failed")
  }
  match raw {
    Some(o) => Ok(Some(@AndroidDatabase.Cursor::from_jobject(o)))
    None => Ok(None)
  }
}

// ============================================================================
// 1. AndroidPimDriver
// ============================================================================

///|
let android_pim_write_hook : Ref[
  ((String, @json.Json) -> Result[@json.Json, String])?,
] = { val: None, }

///|
/// Registers the `ContentResolver` write bridge used for calendar / contact
/// mutations on Android (`op` is one of `upsert_event`, `delete_event`,
/// `upsert_contact`, `delete_contact`; `payload` is the record JSON or `{"id":..}`).
/// Pass `None` to detach. Without a hook, live writes return an error.
pub fn set_android_pim_write_hook(
  hook : ((String, @json.Json) -> Result[@json.Json, String])?,
) -> Unit {
  android_pim_write_hook.val = hook
}

///|
fn pd_id_payload(id : String) -> @json.Json {
  @json.Json::object({ "id": @json.Json::string(id) })
}

///|
fn pd_json_truthy(j : @json.Json) -> Bool {
  match j {
    False | Null => false
    _ => true
  }
}

///|
fn pd_pim_write(
  op : String,
  payload : @json.Json,
) -> Result[@json.Json, String] {
  match android_pim_write_hook.val {
    Some(h) => h(op, payload)
    None =>
      Err("pim_write_unsupported: no ContentResolver write hook registered")
  }
}
