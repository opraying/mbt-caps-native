///|
/// Shared Apple-family implementation of `opraying/caps/Gamepad`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).
pub struct AppleGamepadDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_gamepad.GamepadDriver
}

///|
pub fn AppleGamepadDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleGamepadDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_gamepad.MemoryGamepadDriver::new(),
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for AppleGamepadDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  self.runtime_available
}

///|
pub impl @caps_gamepad.GamepadDriver for AppleGamepadDriver with fn poll_pads(
  self,
) {
  if self.headless {
    return self.fallback.poll_pads()
  }
  if !self.runtime_available {
    return []
  }
  let out : Array[@caps_gamepad.GamepadSnapshot] = []
  let ctrls = @GameController.GCController::controllers()
  let mut idx : Int32 = 0
  for ctrl in ctrls.iter() {
    let dev = ctrl.as_gcdevice()
    let name = dev.vendor_name().unwrap_or(dev.product_category())
    let family = @caps_gamepad.detect_gamepad_family(name)
    let buttons : Array[Double] = []
    let axes : Array[Double] = []
    match ctrl.extended_gamepad() {
      Some(pad) => {
        buttons.push(pad.button_a().value())
        buttons.push(pad.button_b().value())
        buttons.push(pad.button_x().value())
        buttons.push(pad.button_y().value())
        buttons.push(pad.left_shoulder().value())
        buttons.push(pad.right_shoulder().value())
        buttons.push(pad.left_trigger().value())
        buttons.push(pad.right_trigger().value())
        buttons.push(pad.button_menu().value())
        let dpad = pad.dpad()
        buttons.push(dpad.up().value())
        buttons.push(dpad.down().value())
        buttons.push(dpad.left().value())
        buttons.push(dpad.right().value())
        let ls = pad.left_thumbstick()
        let rs = pad.right_thumbstick()
        axes.push(ls.x_axis().value())
        axes.push(ls.y_axis().value())
        axes.push(rs.x_axis().value())
        axes.push(rs.y_axis().value())
      }
      None => ()
    }
    out.push({
      index: idx,
      id: "gc-\{idx}",
      name,
      family,
      connected: true,
      buttons,
      axes,
    })
    idx += 1
  }
  out
}

///|
pub impl @caps_gamepad.GamepadDriver for AppleGamepadDriver with fn rumble(
  self,
  index,
  spec,
) {
  if self.headless {
    return self.fallback.rumble(index, spec)
  }
  ignore(index)
  ignore(spec)
  false
}

///|
pub impl @caps_gamepad.GamepadDriver for AppleGamepadDriver with fn stop_rumble(
  self,
  index,
) {
  if self.headless {
    return self.fallback.stop_rumble(index)
  }
  ignore(index)
  false
}

// ============================================================================
// 11. Cloud Sync (`NSUbiquitousKeyValueStore` + `NSUserActivity` + `StoreKit`)
// ============================================================================

///|
