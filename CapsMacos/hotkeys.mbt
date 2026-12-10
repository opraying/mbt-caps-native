///|
/// Platform implementation of `opraying/caps/Hotkeys` (MacosHotkeyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosHotkeyDriver {
  priv wake : () -> Unit
  priv handles : Map[String, @AppKit.GlobalHotKey]
}

///|
pub fn MacosHotkeyDriver::new(
  wake~ : () -> Unit = fn() { () },
) -> MacosHotkeyDriver {
  { wake, handles: Map([]), }
}

///|
pub fn MacosHotkeyDriver::active_count(self : MacosHotkeyDriver) -> Int32 {
  self.handles.length()
}

///|
pub impl @caps_hotkeys.HotkeyDriver for MacosHotkeyDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_hotkeys.HotkeyDriver for MacosHotkeyDriver with fn register(
  self,
  id,
  accel,
  on_trigger,
) {
  let (kc, mods) = accel.to_macos_carbon(is_macos=true) catch {
    err => return Err("unsupported macOS hotkey: \{err}")
  }
  match self.handles.get(id) {
    Some(prev) => {
      prev.unregister()
      ignore(self.handles.remove(id))
    }
    None => ()
  }
  let wake = self.wake
  match
    @AppKit.GlobalHotKey::register(kc, mods, fn() {
      on_trigger()
      wake()
    }) {
    Some(hk) => {
      self.handles.set(id, hk)
      Ok(())
    }
    None => Err("macOS RegisterEventHotKey failed for id \{id}")
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for MacosHotkeyDriver with fn unregister(
  self,
  id,
) {
  match self.handles.get(id) {
    Some(hk) => {
      hk.unregister()
      ignore(self.handles.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for MacosHotkeyDriver with fn unregister_all(
  self,
) {
  self.handles.each(fn(_k, hk) { hk.unregister() })
  self.handles.clear()
}
