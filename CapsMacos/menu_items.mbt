///|
/// `NSMenuItem`s as the menu and tray drivers build them.

///|
/// The key AppKit shows and listens to for an accelerator like "CmdOrCtrl+O",
/// with its modifiers. A single character alone means Command with it.
fn macos_key_equivalent(
  accelerator : String,
) -> (String, @Objc2Runtime.Bitflags[@AppKit.NSEventModifierFlags]) {
  let command = @AppKit.NSEventModifierFlags::command()
  let none : @Objc2Runtime.Bitflags[@AppKit.NSEventModifierFlags] = @Objc2Runtime.Bitflags::empty()
  if accelerator.length() <= 1 {
    return (accelerator, if accelerator == "" { none } else { command })
  }
  let chord = @caps_hotkeys.parse_accelerator(accelerator) catch {
    _ => return ("", none)
  }
  let key = match chord.key {
    Letter(c) => c.to_ascii_lowercase().to_string()
    Digit(n) => n.to_string()
    Function(n) => (0xF703 + n).unsafe_to_char().to_string()
    Space => " "
    Enter => "\r"
    Tab => "\t"
    Escape => "\u{1b}"
    Backspace => "\u{8}"
    Delete => "\u{F728}"
    Insert => "\u{F727}"
    Home => "\u{F729}"
    End => "\u{F72B}"
    PageUp => "\u{F72C}"
    PageDown => "\u{F72D}"
    Up => "\u{F700}"
    Down => "\u{F701}"
    Left => "\u{F702}"
    Right => "\u{F703}"
    Minus => "-"
    Equal => "="
    BracketLeft => "["
    BracketRight => "]"
    Backslash => "\\"
    Semicolon => ";"
    Quote => "'"
    Backquote => "`"
    Comma => ","
    Period => "."
    Slash => "/"
  }
  let mut mask = none
  let held = chord.modifiers
  if held.meta || held.cmd_or_ctrl {
    mask = mask | command
  }
  if held.ctrl {
    mask = mask | @AppKit.NSEventModifierFlags::control()
  }
  if held.alt {
    mask = mask | @AppKit.NSEventModifierFlags::option()
  }
  if held.shift {
    mask = mask | @AppKit.NSEventModifierFlags::shift()
  }
  (key, mask)
}

///|
fn macos_add_menu_item(
  menu : @AppKit.NSMenu,
  label : String,
  on_click : () -> Unit,
  accelerator~ : String?,
  enabled~ : Bool,
  checked~ : Bool,
) -> @Objc2Runtime.Subscription {
  let (key, mask) = macos_key_equivalent(accelerator.unwrap_or(""))
  let item = @AppKit.NSMenuItem::alloc().init_with_title(
    label,
    action=None,
    key_equivalent=key,
  )
  item.set_key_equivalent_modifier_mask(mask)
  item.set_enabled(enabled)
  item.set_state(if checked { 1L } else { 0L })
  let sub = item.on_action(fn(_item) { on_click() })
  menu.add_item(item)
  sub
}

///|
fn macos_add_submenu(
  menu : @AppKit.NSMenu,
  label : String,
  enabled~ : Bool,
) -> @AppKit.NSMenu {
  let inner = @AppKit.NSMenu::new_popup(title=label)
  let item = @AppKit.NSMenuItem::alloc().init_with_title(
    label,
    action=None,
    key_equivalent="",
  )
  item.set_enabled(enabled)
  item.set_submenu(Some(inner))
  menu.add_item(item)
  inner
}
