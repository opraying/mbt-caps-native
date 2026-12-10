///|
/// Lightweight AppKit/Objc2 appearance, reduce-motion, and `NSApp` probes
/// shared across `driver/caps`, `driver`, `app_runner`, and `shell/runner`.

///|
pub fn macos_ns_app_is_nil() -> Bool {
  match @Objc2Runtime.dlsym(@Objc2Runtime.Ptr::null(), "NSApp") {
    Some(sym) => sym.read_u64() == 0UL
    None => true
  }
}

///|
/// Return `true` when `appearance` best matches `NSAppearanceNameDarkAqua`
/// (covering `DarkAqua`, `VibrantDark`, and high-contrast dark appearances).
pub fn macos_appearance_is_dark(appearance : @AppKit.NSAppearance) -> Bool {
  let names = @Foundation.NSArrayOf::from_array(
    [
      @Foundation.NSString::of("NSAppearanceNameAqua"),
      @Foundation.NSString::of("NSAppearanceNameDarkAqua"),
    ][:],
  )
  match appearance.best_match_from_appearances_with_names(names) {
    Some(matched) => matched.contains("Dark")
    None => appearance.name().contains("Dark")
  }
}

///|
/// Return `true` when `view`'s `effectiveAppearance` currently resolves to dark mode.
pub fn macos_view_is_dark(view : @AppKit.NSView) -> Bool {
  let names = @Foundation.NSArrayOf::from_array(
    [
      @Foundation.NSString::of("NSAppearanceNameAqua"),
      @Foundation.NSString::of("NSAppearanceNameDarkAqua"),
    ][:],
  )
  match
    view
    .as_nsappearancecustomization()
    .effective_appearance()
    .best_match_from_appearances_with_names(names) {
    Some(matched) => matched.contains("Dark")
    None => view.is_dark_mode()
  }
}

///|
/// Return `true` when `win`'s `effectiveAppearance` currently resolves to dark mode.
pub fn macos_window_is_dark(win : @AppKit.NSWindow) -> Bool {
  let names = @Foundation.NSArrayOf::from_array(
    [
      @Foundation.NSString::of("NSAppearanceNameAqua"),
      @Foundation.NSString::of("NSAppearanceNameDarkAqua"),
    ][:],
  )
  match
    win
    .as_nsappearancecustomization()
    .effective_appearance()
    .best_match_from_appearances_with_names(names) {
    Some(matched) => matched.contains("Dark")
    None => win.is_dark_mode()
  }
}

///|
/// Return `true` when macOS Accessibility "Reduce motion" is enabled.
pub fn macos_should_reduce_motion() -> Bool {
  @AppKit.is_reduce_motion_enabled()
}
