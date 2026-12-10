///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/CloudSync` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosCloudSyncDriver = @apple_common.AppleCloudSyncDriver

///|
pub fn ios_cloud_sync_driver(headless~ : Bool = false) -> IosCloudSyncDriver {
  @apple_common.AppleCloudSyncDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
