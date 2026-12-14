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
  assert_true(bundle.kv_driver() is Some(_))
  assert_true(bundle.secret_driver() is Some(_))
  assert_true(bundle.net_io_driver() is Some(_))

  let sess = @cap_session.CapSession::new(bundle)
  assert_eq(sess.dispatch("origin", "set", [Str("k1"), Str("v1")]), Ok(Void))
  assert_eq(sess.dispatch("origin", "get", [Str("k1")]), Ok(Str("v1")))
  assert_eq(
    sess.dispatch("defaults", "set", [Str("theme"), Str("spatial")]),
    Ok(Str("spatial")),
  )
  assert_eq(
    sess.dispatch("defaults", "get", [Str("theme")]),
    Ok(Str("spatial")),
  )
  assert_eq(
    sess.dispatch("secrets", "set", [Str("tok"), Str("vision-secret")]),
    Ok(Bool(true)),
  )
  assert_eq(
    sess.dispatch("secrets", "get", [Str("tok")]),
    Ok(Str("vision-secret")),
  )
  assert_eq(sess.dispatch("net", "completionWake", []), Ok(Bool(true)))
  assert_eq(sess.dispatch("io", "pollPacket", []), Ok(Undef))
  sess.close()
  let b_live = @caps.visionos_cap_bundle(app_id="app.vision", headless=false)
  assert_true(b_live.kv_driver() is Some(_))
  assert_true(b_live.secret_driver() is Some(_))
  assert_true(b_live.net_io_driver() is Some(_))
}
