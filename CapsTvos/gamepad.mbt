///|
/// Platform implementation of `opraying/caps/Gamepad` (TvOsGamepadDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsGamepadDriver {
  priv mem : @caps_gamepad.MemoryGamepadDriver?
}

///|
pub fn TvOsGamepadDriver::new(headless~ : Bool = false) -> TvOsGamepadDriver {
  let mem = if headless {
    Some(@caps_gamepad.MemoryGamepadDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_gamepad.GamepadDriver for TvOsGamepadDriver with fn is_supported(
  self,
) {
  match self.mem {
    Some(m) => @caps_gamepad.GamepadDriver::is_supported(m)
    None => @GameController.GCController::static_class() is Some(_)
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for TvOsGamepadDriver with fn poll_pads(
  self,
) {
  match self.mem {
    Some(m) => return @caps_gamepad.GamepadDriver::poll_pads(m)
    None => ()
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
      None =>
        // Siri Remote exposes `GCMicroGamepad` on Apple TV.
        match ctrl.micro_gamepad() {
          Some(micro) => {
            buttons.push(micro.button_a().value())
            buttons.push(micro.button_x().value())
            buttons.push(micro.button_menu().value())
            let dpad = micro.dpad()
            buttons.push(dpad.up().value())
            buttons.push(dpad.down().value())
            buttons.push(dpad.left().value())
            buttons.push(dpad.right().value())
            axes.push(dpad.x_axis().value())
            axes.push(dpad.y_axis().value())
          }
          None => ()
        }
    }
    out.push({
      index: idx,
      id: "tvos-gc-\{idx}",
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
pub impl @caps_gamepad.GamepadDriver for TvOsGamepadDriver with fn rumble(
  self,
  index,
  spec,
) {
  match self.mem {
    Some(m) => @caps_gamepad.GamepadDriver::rumble(m, index, spec)
    None => {
      let c = spec.clamped()
      let intensity = if c.low_freq > c.high_freq {
        c.low_freq
      } else {
        c.high_freq
      }
      let sharpness = c.high_freq
      let duration_sec = c.duration_ms.to_double() / 1000.0
      tvos_play_controller_ahap(
        Some(index),
        tvos_continuous_ahap(intensity, sharpness, duration_sec),
      )
    }
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for TvOsGamepadDriver with fn stop_rumble(
  self,
  index,
) {
  match self.mem {
    Some(m) => @caps_gamepad.GamepadDriver::stop_rumble(m, index)
    None => tvos_stop_controller_haptics(index)
  }
}

// ============================================================================
// 3. TvOsGameServicesDriver (`GameKit`: GKLocalPlayer, Leaderboards, Achievements)
// ============================================================================

///|
