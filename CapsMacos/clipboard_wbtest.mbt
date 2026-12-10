///|
test "MacosClipboardDriver 3-tier fidelity copy (Plain / Markdown / Rich HTML & RTF) with lossless fallback" {
  let drv = MacosClipboardDriver::new(headless=true)
  drv.write_fidelity_tiers(
    "App Docs",
    markdown=Some("[**App** Docs](https://example.com)"),
    html=Some("<a href=\"https://example.com\"><b>App</b> Docs</a>"),
    rtf=Some("{\\rtf1\\ansi {\\b App} Docs}"),
  )
  assert_eq(@caps_clipboard.ClipboardDriver::read_text(drv), "App Docs")
  assert_eq(
    @caps_clipboard.ClipboardDriver::read_html(drv),
    Some("<a href=\"https://example.com\"><b>App</b> Docs</a>"),
  )
  assert_eq(drv.read_markdown(), Some("[**App** Docs](https://example.com)"))
  assert_eq(drv.read_rtf(), Some("{\\rtf1\\ansi {\\b App} Docs}"))
  assert_eq(
    drv.read_best_tier("html"),
    ("html", "<a href=\"https://example.com\"><b>App</b> Docs</a>"),
  )
  assert_eq(drv.read_best_tier("rtf"), ("rtf", "{\\rtf1\\ansi {\\b App} Docs}"))
  assert_eq(
    drv.read_best_tier("markdown"),
    ("markdown", "[**App** Docs](https://example.com)"),
  )
  assert_eq(drv.read_best_tier("plain"), ("plain", "App Docs"))

  // Markdown-only write falls back from html/rtf -> markdown -> plain
  drv.write_fidelity_tiers("Hello", markdown=Some("**Hello**"))
  assert_eq(drv.read_best_tier("html"), ("markdown", "**Hello**"))
  assert_eq(drv.read_best_tier("rtf"), ("markdown", "**Hello**"))
  assert_eq(drv.read_best_tier("plain"), ("plain", "Hello"))

  // Plain-only write clears higher tiers and resolves losslessly to plain
  @caps_clipboard.ClipboardDriver::write_text(drv, "plain only")
  assert_eq(@caps_clipboard.ClipboardDriver::read_html(drv), None)
  assert_eq(drv.read_markdown(), None)
  assert_eq(drv.read_rtf(), None)
  assert_eq(drv.read_best_tier("html"), ("plain", "plain only"))
  assert_eq(drv.read_best_tier("markdown"), ("plain", "plain only"))
}
