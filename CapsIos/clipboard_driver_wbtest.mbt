///|
test "IosClipboardDriver 3-tier fidelity copy (Plain / Markdown / Rich HTML & RTF) with lossless fallback" {
  let caps = IosCapBridge::new()
  let drv = IosClipboardDriver::new(caps)
  drv.write_fidelity_tiers(
    "App iOS",
    markdown=Some("**App** *iOS*"),
    html=Some("<span><b>App</b> <i>iOS</i></span>"),
    rtf=Some("{\\rtf1\\ansi {\\b App} {\\i iOS}}"),
  )
  assert_eq(@caps_clipboard.ClipboardDriver::read_text(drv), "App iOS")
  assert_eq(
    @caps_clipboard.ClipboardDriver::read_html(drv),
    Some("<span><b>App</b> <i>iOS</i></span>"),
  )
  assert_eq(drv.read_markdown(), Some("**App** *iOS*"))
  assert_eq(drv.read_rtf(), Some("{\\rtf1\\ansi {\\b App} {\\i iOS}}"))
  assert_eq(
    drv.read_best_tier("html"),
    ("html", "<span><b>App</b> <i>iOS</i></span>"),
  )
  assert_eq(
    drv.read_best_tier("rtf"),
    ("rtf", "{\\rtf1\\ansi {\\b App} {\\i iOS}}"),
  )
  assert_eq(drv.read_best_tier("markdown"), ("markdown", "**App** *iOS*"))
  assert_eq(drv.read_best_tier("plain"), ("plain", "App iOS"))

  // Markdown-only fallback chain: html/rtf -> markdown -> plain
  drv.write_fidelity_tiers("Note", markdown=Some("`Note`"))
  assert_eq(drv.read_best_tier("html"), ("markdown", "`Note`"))
  assert_eq(drv.read_best_tier("rtf"), ("markdown", "`Note`"))
  assert_eq(drv.read_best_tier("plain"), ("plain", "Note"))

  // Plain write clears higher tiers and falls back losslessly to plain text
  @caps_clipboard.ClipboardDriver::write_text(drv, "plain ios")
  assert_eq(@caps_clipboard.ClipboardDriver::read_html(drv), None)
  assert_eq(drv.read_markdown(), None)
  assert_eq(drv.read_rtf(), None)
  assert_eq(drv.read_best_tier("html"), ("plain", "plain ios"))
  assert_eq(drv.read_best_tier("markdown"), ("plain", "plain ios"))
}
