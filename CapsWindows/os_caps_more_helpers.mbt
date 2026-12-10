///|
/// Windows Win32 / Winbio / Windns / Shellapi OS capability drivers for
/// `caps/{menu,clipboard,biometrics,camera,haptics,share,process,netproxy,discovery,permissions}`.

///|
fn to_winuser_menu_items(
  items : Array[@caps_menu.MenuItemSpec],
) -> Array[@Winuser.PopupMenuItem] {
  let out : Array[@Winuser.PopupMenuItem] = []
  for item in items {
    match item.kind {
      Separator => out.push(@Winuser.PopupMenuItem::Separator)
      Submenu =>
        out.push(
          @Winuser.PopupMenuItem::submenu(
            item.label,
            to_winuser_menu_items(item.submenu),
            enabled=item.enabled,
          ),
        )
      Checkbox | Radio | Normal =>
        out.push(
          @Winuser.PopupMenuItem::item(
            item.label,
            item.id,
            enabled=item.enabled,
            checked=item.checked,
            shortcut=item.accelerator.unwrap_or(""),
          ),
        )
    }
  }
  out
}
