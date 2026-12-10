///|
/// Platform implementation of `opraying/caps/Gamepad` (AndroidGamepadDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidGamepadDriver {
  headless : Bool
  priv mem : @caps_gamepad.MemoryGamepadDriver
}

///|
pub fn AndroidGamepadDriver::new(
  headless~ : Bool = false,
) -> AndroidGamepadDriver {
  { headless, mem: @caps_gamepad.MemoryGamepadDriver::new(supported=true), }
}

///|
pub fn AndroidGamepadDriver::connect_pad(
  self : AndroidGamepadDriver,
  index : Int32,
  id : String,
  name : String,
  buttons~ : Array[Double] = [],
  axes~ : Array[Double] = [],
) -> @caps_gamepad.GamepadSnapshot {
  self.mem.connect_pad(index, id, name, buttons~, axes~)
}

///|
pub impl @caps_gamepad.GamepadDriver for AndroidGamepadDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_gamepad.GamepadDriver::is_supported(self.mem)
  }
  @JniRuntime.is_android()
}

///|
pub impl @caps_gamepad.GamepadDriver for AndroidGamepadDriver with fn poll_pads(
  self,
) {
  if self.headless {
    return @caps_gamepad.GamepadDriver::poll_pads(self.mem)
  }
  if !@JniRuntime.is_android() {
    return []
  }
  let out : Array[@caps_gamepad.GamepadSnapshot] = []
  match @AndroidView.InputDevice::device_ids() {
    Some(ids_arr) => {
      let len = ids_arr.length()
      let mut idx : Int32 = 0
      for i = 0; i < len; i = i + 1 {
        let dev_id = ids_arr.get(i)
        match @AndroidView.InputDevice::get_device(dev_id) {
          Some(dev) => {
            let is_pad = dev.supports_source(
                @AndroidView.InputDevice_SOURCE_GAMEPAD,
              ) ||
              dev.supports_source(@AndroidView.InputDevice_SOURCE_JOYSTICK)
            if is_pad {
              let name = dev.name().unwrap_or("Android Gamepad")
              let desc = dev.descriptor().unwrap_or("input-\{dev_id}")
              out.push({
                index: idx,
                id: desc,
                name,
                family: @caps_gamepad.detect_gamepad_family(name),
                connected: true,
                buttons: [],
                axes: [],
              })
              idx += 1
            }
          }
          None => ()
        }
      }
    }
    None => ()
  }
  out
}

///|
pub impl @caps_gamepad.GamepadDriver for AndroidGamepadDriver with fn rumble(
  self,
  index,
  spec,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::rumble(self.mem, index, spec)
  } else {
    false
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for AndroidGamepadDriver with fn stop_rumble(
  self,
  index,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::stop_rumble(self.mem, index)
  } else {
    false
  }
}

// ============================================================================
// 11. AndroidCloudSyncDriver (Android Auto Backup / SharedPreferences + Share)
// ============================================================================

///|
