///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Video`
/// driver. Native calls are gated only by `headless`, matching the
/// other macOS drivers.
pub type MacosVideoDriver = @apple_common.AppleVideoDriver

///|
pub fn macos_video_driver(
  headless~ : Bool = false,
) -> MacosVideoDriver {
  @apple_common.AppleVideoDriver::new(headless~)
}
