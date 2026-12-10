///|
test "Slice AE Web CryptoSession, NotificationHost & DndHost work cleanly in JS/Node" {
  let cs = @caps.new_web_crypto_session()
  let rnd = cs.get_random_values(32)
  assert_eq(rnd.length(), 32)
  let uuid = cs.random_uuid()
  assert_eq(uuid.length(), 36)
  let (meta, _) = cs.dispatch(
    "{\"op\":\"generateKey\",\"algorithm\":\"AES-GCM\",\"length\":256,\"extractable\":true,\"usages\":[\"encrypt\",\"decrypt\"]}",
    b"", b"",
  )
  assert_true(meta.contains("\"keyId\":1"))

  let notif = @caps.new_web_notification_host()
  notif.show({
    id: "web-n1",
    title: "Hi",
    body: "Web",
    subtitle: None,
    silent: true,
    actions: [],
  })
  assert_eq(notif.active_count(), 1)
  notif.close_all()
  assert_eq(notif.active_count(), 0)

  let dnd = @caps.new_web_dnd_host()
  dnd.push_event({
    kind: @caps_desktop_io.FileDropEventKind::Drop,
    x: 5.0,
    y: 6.0,
    paths: ["file.txt"],
    mime_types: ["text/plain"],
  })
  assert_eq(dnd.pending_len(), 1)
  dnd.reset_for_reload()
  assert_eq(dnd.pending_len(), 0)
}
