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

///|
test "CapSession mounts WebKvStorageDriver, WebSecretStoreDriver, WebNetIoDriver, and file_panel_factory" {
  let core = @caps_bundle.CoreCapHooks::memory(platform="web")
  let bridge = @caps.WebCapBridge::new()
  bridge.net_stub_response(
    "https://example.test/ping",
    status=200,
    body="pong",
    content_type="text/plain",
  )
  let wakes = Ref(0)
  let bundle = @caps.web_cap_bundle(
    core~,
    app_id="cap-session-web-test",
    headless=true,
    bridge=Some(bridge),
    on_wake=fn() { wakes.val += 1 },
  )
  assert_true(bundle.kv_driver() is Some(_))
  assert_true(bundle.secret_driver() is Some(_))
  assert_true(bundle.net_io_driver() is Some(_))
  assert_true(bundle.file_panel_factory is Some(_))
  let sess = @cap_session.CapSession::new(bundle)
  ignore(sess.dispatch("origin", "set", [Str("k1"), Str("v1")]))
  assert_eq(sess.dispatch("origin", "get", [Str("k1")]), Ok(Str("v1")))
  ignore(sess.dispatch("secrets", "set", [Str("tok"), Str("s3cr3t")]))
  assert_eq(sess.dispatch("secrets", "get", [Str("tok")]), Ok(Str("s3cr3t")))
  let h = match
    sess.dispatch("net", "start", [Str("https://example.test/ping"), Undef]) {
    Ok(Int(id)) => id
    _ => fail("expected net.start handle")
  }
  assert_true(h > 0)
  assert_true(wakes.val >= 1)
  match sess.dispatch("net", "poll", []) {
    Ok(Str(ev)) => assert_true(ev.contains("\"status\":200"))
    _ => fail("expected net.poll result")
  }
  assert_eq(
    sess.dispatch("net", "takeBuffer", [Number(h.to_double())]),
    Ok(ExternalBytes(b"pong")),
  )
  sess.close()
}
