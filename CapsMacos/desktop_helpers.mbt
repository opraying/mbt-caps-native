///|
/// Pure-MoonBit macOS multi-display, secondary NSWindow, SystemTrayItem,
/// and Carbon GlobalHotKey adapters over `opraying/objc2/AppKit`.

///|
fn macos_rect_from_cg(r : @CoreFoundation.CGRect) -> @caps_window.DisplayRect {
  {
    x: r.origin.x,
    y: r.origin.y,
    width: if r.size.width > 0.0 {
      r.size.width
    } else {
      1.0
    },
    height: if r.size.height > 0.0 {
      r.size.height
    } else {
      1.0
    },
  }
}

///|
fn macos_vfx_material_code(name : String) -> Int32 {
  match name {
    "titlebar" => @AppKit.NSVisualEffectMaterialTitlebar.to_int()
    "selection" => @AppKit.NSVisualEffectMaterialSelection.to_int()
    "menu" => @AppKit.NSVisualEffectMaterialMenu.to_int()
    "popover" => @AppKit.NSVisualEffectMaterialPopover.to_int()
    "sidebar" => @AppKit.NSVisualEffectMaterialSidebar.to_int()
    "header-view" => @AppKit.NSVisualEffectMaterialHeaderView.to_int()
    "sheet" => @AppKit.NSVisualEffectMaterialSheet.to_int()
    "hud" => 13
    _ => @AppKit.NSVisualEffectMaterialUnderWindowBackground.to_int()
  }
}

///|
/// The zone the user has set now, not the one the app was started in.
fn macos_utc_offset_ms(at_ms : Double) -> Double {
  let date = @Foundation.NSDate::date_with_time_interval_since1970(
    at_ms / 1000.0,
  )
  @Foundation.NSTimeZone::local_time_zone()
  .seconds_from_gmt_for_date(date)
  .to_double() *
  1000.0
}
