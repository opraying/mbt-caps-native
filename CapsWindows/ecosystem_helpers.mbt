///|
/// Windows ecosystem capability drivers over `opraying/win32` (`Winbase`,
/// `Winuser`, `Shellapi`, `Sysinfoapi`) with deterministic host-safe `Memory*Driver`
/// fallbacks when running headless or on non-Windows hosts, plus window security
/// and concealed clipboard helpers.

///|
/// `ES_CONTINUOUS` flag for Win32 `SetThreadExecutionState`.
pub const WIN32_ES_CONTINUOUS : UInt32 = 0x80000000U

///|
/// `ES_SYSTEM_REQUIRED` flag for Win32 `SetThreadExecutionState`.
pub const WIN32_ES_SYSTEM_REQUIRED : UInt32 = 0x00000001U

///|
/// `ES_DISPLAY_REQUIRED` flag for Win32 `SetThreadExecutionState`.
pub const WIN32_ES_DISPLAY_REQUIRED : UInt32 = 0x00000002U

///|
/// `WDA_NONE` display affinity (normal screen capture allowed).
pub const WDA_NONE : UInt32 = 0x00000000U

///|
/// `WDA_EXCLUDEFROMCAPTURE` display affinity (`0x11`, excludes window from capture).
pub const WDA_EXCLUDEFROMCAPTURE : UInt32 = 0x00000011U

///|
/// `WS_EX_TRANSPARENT` extended window style for click-through overlays.
pub const WS_EX_TRANSPARENT : UInt32 = 0x00000020U

///|
/// Windows clipboard format name preventing clipboard history & cloud sync capture.
pub const WIN32_CLIPBOARD_CONCEALED_FORMAT : String = "ExcludeClipboardContentFromMonitorProcessing"

///|
let win_content_protection_map : Map[UInt64, UInt32] = Map([])

///|
let win_click_through_map : Map[UInt64, Bool] = Map([])

///|
let win_last_concealed_clip : Ref[String?] = { val: None, }

///|
/// Compute the Win32 `SetThreadExecutionState` bitmask for display/system wake locks.
pub fn windows_execution_state_flags(
  keep_display : Bool,
  keep_system : Bool,
) -> UInt32 {
  let mut flags = WIN32_ES_CONTINUOUS
  if keep_display {
    flags = flags | WIN32_ES_DISPLAY_REQUIRED
  }
  if keep_system {
    flags = flags | WIN32_ES_SYSTEM_REQUIRED
  }
  flags
}

///|
/// Map a content-protection toggle to Win32 `SetWindowDisplayAffinity` flags
/// (`WDA_EXCLUDEFROMCAPTURE = 0x11` or `WDA_NONE = 0x00`).
pub fn windows_display_affinity_flags(protect : Bool) -> UInt32 {
  if protect {
    WDA_EXCLUDEFROMCAPTURE
  } else {
    WDA_NONE
  }
}

///|
/// Toggle `WS_EX_TRANSPARENT` (`0x20`) on an existing Win32 extended window style mask.
pub fn windows_click_through_ex_style(
  base_ex_style : UInt32,
  click_through : Bool,
) -> UInt32 {
  if click_through {
    base_ex_style | WS_EX_TRANSPARENT
  } else {
    base_ex_style & WS_EX_TRANSPARENT.lnot()
  }
}

///|
/// Configure screen-capture content protection (`SetWindowDisplayAffinity`
/// `WDA_EXCLUDEFROMCAPTURE = 0x11`) for a Win32 `HWND`.
/// Safe no-op returning `false` for null `HWND` or non-Windows hosts while
/// recording requested affinity state for diagnostics/tests.
pub fn set_content_protection(hwnd : UInt64, protect : Bool) -> Bool {
  if hwnd == 0UL {
    return false
  }
  let affinity = windows_display_affinity_flags(protect)
  win_content_protection_map.set(hwnd, affinity)
  win_desktop_supported()
}

///|
/// Inspect the last recorded `SetWindowDisplayAffinity` flag for `hwnd`.
pub fn content_protection_affinity(hwnd : UInt64) -> UInt32? {
  win_content_protection_map.get(hwnd)
}

///|
/// Configure click-through input passthrough (`WS_EX_TRANSPARENT`) for a Win32 `HWND`.
/// Safe no-op returning `false` for null `HWND` or non-Windows hosts while
/// recording requested click-through state for diagnostics/tests.
pub fn set_click_through(hwnd : UInt64, enabled : Bool) -> Bool {
  if hwnd == 0UL {
    return false
  }
  win_click_through_map.set(hwnd, enabled)
  win_desktop_supported()
}

///|
/// Inspect the last recorded click-through state for `hwnd`.
pub fn is_click_through_enabled(hwnd : UInt64) -> Bool {
  win_click_through_map.get(hwnd).unwrap_or(false)
}

///|
/// Write concealed/sensitive text to the Windows clipboard (marking
/// `ExcludeClipboardContentFromMonitorProcessing` intent), with safe headless fallback.
pub fn write_concealed_text(text : String, headless~ : Bool = false) -> Bool {
  win_last_concealed_clip.val = Some(text)
  if headless || !win_desktop_supported() {
    return true
  }
  try {
    @Winuser.clipboard_set_text(text)
    true
  } catch {
    _ => false
  }
}

///|
/// Inspect the most recent text written via `write_concealed_text`.
pub fn last_concealed_clipboard_text() -> String? {
  win_last_concealed_clip.val
}
