///|
/// iOS-specific store-extension helper wrappers around `opraying/caps-native/CapsApple`.

///|
fn ios_next_store_ext_class_name(prefix : String) -> String {
  @apple_common.apple_next_store_class_name(prefix)
}

///|
fn ios_store_now_ms() -> Int64 {
  @apple_common.apple_now_ms_wall()
}

///|
fn ios_store_decode_utf8_lossy(bytes : Bytes) -> String {
  @apple_common.apple_decode_utf8_lossy(bytes)
}

///|
fn ios_store_truncate_str(s : String, max_len : Int32) -> String {
  @apple_common.apple_truncate_str(s, max_len)
}

///|
fn ios_store_write_bytes_atomic(
  path : String,
  bytes : Bytes,
) -> Result[Unit, String] {
  @apple_common.apple_write_bytes_atomic(path, bytes)
}

///|
fn ios_store_trim_trailing_slash(path : String) -> String {
  @apple_common.apple_trim_trailing_slash(path)
}

///|
fn ios_store_is_safe_segment(seg : String) -> Bool {
  @apple_common.apple_is_safe_segment(seg)
}

///|
fn ios_store_is_safe_rel_path(path : String) -> Bool {
  @apple_common.apple_is_safe_rel_path(path)
}

///|
fn ios_classify_mx_crash_kind(
  reason : String,
) -> @caps_diagnostics.ExitReasonKind {
  @apple_common.apple_classify_mx_crash_kind(reason)
}
