///|
/// macOS-specific commerce/push helper wrappers around `opraying/caps-native/CapsApple`.

///|
fn macos_hex_encode_bytes(data : Bytes) -> String {
  @apple_common.apple_hex_encode(data)
}
