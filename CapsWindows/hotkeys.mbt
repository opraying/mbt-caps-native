///|
/// Platform implementation of `opraying/caps/Hotkeys` (WindowsHotkeyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsHotkeyDriver {
  priv hwnd_provider : () -> UInt64
  priv by_id : Map[String, WinHotkeySlot]
  priv num_to_id : Map[Int32, String]
  priv mut next_num_id : Int32
}

///|
pub fn WindowsHotkeyDriver::new(
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
) -> WindowsHotkeyDriver {
  { hwnd_provider, by_id: Map([]), num_to_id: Map([]), next_num_id: 1, }
}

///|
pub fn WindowsHotkeyDriver::dispatch_wm_hotkey(
  self : WindowsHotkeyDriver,
  wparam : UInt64,
  lparam : UInt64,
) -> Bool {
  let ev = @Winuser.decode_wm_hotkey(wparam, lparam)
  match self.num_to_id.get(ev.id) {
    Some(id) =>
      match self.by_id.get(id) {
        Some(slot) => {
          (slot.on_trigger)()
          true
        }
        None => false
      }
    None => false
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for WindowsHotkeyDriver with fn is_supported(
  _self,
) {
  win_desktop_supported()
}

///|
pub impl @caps_hotkeys.HotkeyDriver for WindowsHotkeyDriver with fn register(
  self,
  id,
  accel,
  on_trigger,
) {
  let (vk, mods) = accel.to_win32_hotkey(is_win=true, no_repeat=true) catch {
    err => return Err("unsupported Win32 hotkey: \{err}")
  }
  @caps_hotkeys.HotkeyDriver::unregister(self, id)
  let num_id = self.next_num_id
  self.next_num_id += 1
  try {
    let hk = @Winuser.GlobalHotkey::register(
      (self.hwnd_provider)(),
      num_id,
      mods,
      vk,
    )
    self.by_id.set(id, { hk, on_trigger, })
    self.num_to_id.set(num_id, id)
    Ok(())
  } catch {
    err => Err("Winuser.register_hot_key failed: \{err}")
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for WindowsHotkeyDriver with fn unregister(
  self,
  id,
) {
  match self.by_id.get(id) {
    Some(slot) => {
      ignore(self.num_to_id.remove(slot.hk.id()))
      slot.hk.unregister()
      ignore(self.by_id.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for WindowsHotkeyDriver with fn unregister_all(
  self,
) {
  self.by_id.each(fn(_k, slot) { slot.hk.unregister() })
  self.by_id.clear()
  self.num_to_id.clear()
}
