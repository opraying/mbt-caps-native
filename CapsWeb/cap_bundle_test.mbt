///|
test "web_cap_bundle mounts implemented drivers and reports PTY/process unavailable" {
  let core = @caps_bundle.CoreCapHooks::memory(platform="web")
  let bundle = @caps.web_cap_bundle(core~)
  assert_eq((bundle.core.sys_info)().platform, "web")
  let clip = bundle.clipboard
  clip.write_text("hello-web")
  assert_eq(clip.read_text(), "hello-web")
  assert_eq(@caps_terminal.PtyDriver::is_supported(bundle.pty), false)
  assert_eq(@caps_process.ProcessDriver::is_supported(bundle.process), false)
  match
    @caps_terminal.PtyDriver::spawn(
      bundle.pty,
      @caps_terminal.PtySpawnSpec::new("sh"),
    ) {
    Err(msg) => assert_true(msg.contains("unavailable"))
    Ok(_) => fail("PTY must not spawn on the web platform")
  }
  ignore(bundle.window_manager)
  ignore(bundle.audio)
  ignore(bundle.notification)
  ignore(bundle.crypto)
  ignore(bundle.sqlite)
}
