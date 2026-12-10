///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/CloudSync` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosCloudSyncDriver = @apple_common.AppleCloudSyncDriver

///|
pub fn macos_cloud_sync_driver(
  headless~ : Bool = false,
) -> MacosCloudSyncDriver {
  @apple_common.AppleCloudSyncDriver::new(headless~, runtime_available=true)
}
