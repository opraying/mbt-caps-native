///|
test "WebFilePanelDriver::file_panel_write checks put_bytes result" {
  let store = WebIndexedDbStore::new("web-fp-write-test")
  let fp = WebFilePanelDriver::new(store)
  // Valid picked path succeeds and persists bytes
  fp.picked.push(("hello.txt", "imports/hello.txt"))
  fp.status = "ready"
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_write(fp, 0, 0L, b"abc"),
    3,
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_write(fp, 0, 2L, b"XYZ"),
    3,
  )
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_read_bytes(fp, 0, 0L, 10),
    b"abXYZ",
  )
  // Empty clean path causes put_bytes to return "" -> file_panel_write returns -1
  fp.picked.push(("bad", ""))
  assert_eq(
    @cap_session.FilePanelDriver::file_panel_write(fp, 1, 0L, b"fail"),
    -1,
  )
}
