///|
test "visionos_cap_bundle headless=true configures Headset form factor and OpticId biometrics" {
  let bundle = @caps.visionos_cap_bundle(app_id="app.vision", headless=true)
  assert_eq((bundle.core.sys_info)().platform, "visionos")
  assert_eq(bundle.device.form_factor(), @caps_device.DeviceFormFactor::Headset)
  assert_eq(
    bundle.biometrics.availability(),
    @caps_biometrics.BiometricStatus::Available(
      @caps_biometrics.BiometricKind::OpticId,
    ),
  )
  let b_live = @caps.visionos_cap_bundle(app_id="app.vision", headless=false)
  assert_true(b_live.kv_driver() is Some(_))
  assert_true(b_live.secret_driver() is Some(_))
  assert_true(b_live.net_io_driver() is Some(_))
}
