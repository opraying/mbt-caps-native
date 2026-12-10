///|
test "visionos_cap_bundle headless=true configures Headset form factor and OpticId biometrics" {
  let bundle = @caps.visionos_cap_bundle(
    app_id="dev.holt.vision",
    headless=true,
  )
  assert_eq((bundle.core.sys_info)().platform, "visionos")
  assert_eq(bundle.device.form_factor(), @caps_device.DeviceFormFactor::Headset)
  assert_eq(
    bundle.biometrics.availability(),
    @caps_biometrics.BiometricStatus::Available(
      @caps_biometrics.BiometricKind::OpticId,
    ),
  )
}
