///|
/// Platform implementation of `opraying/caps/Haptics` (`TvOsHapticsDriver`) routing
/// tactile feedback to connected `GCController`s via `GCDeviceHaptics` ->
/// `CHHapticEngine` AHAP playback. Returns `false` honestly when no controller
/// supporting haptics is connected.

///|
let tvos_active_haptic_engines : Map[Int32, @CoreHaptics.CHHapticEngine] = Map([])

///|
fn tvos_find_haptic_controller(
  target_idx : Int32?,
) -> (Int32, @GameController.GCDeviceHaptics)? {
  if !@UIKit.is_uikit_available() ||
    @GameController.GCController::static_class() is None ||
    @CoreHaptics.CHHapticEngine::static_class() is None {
    return None
  }
  let ctrls = @GameController.GCController::controllers()
  let mut idx : Int32 = 0
  for ctrl in ctrls.iter() {
    let matches = match target_idx {
      Some(want) => idx == want
      None => true
    }
    if matches {
      match ctrl.haptics() {
        Some(dh) => return Some((idx, dh))
        None => ()
      }
    }
    idx += 1
  }
  None
}

///|
fn tvos_get_or_create_haptic_engine(
  idx : Int32,
  dh : @GameController.GCDeviceHaptics,
) -> @CoreHaptics.CHHapticEngine? {
  match tvos_active_haptic_engines.get(idx) {
    Some(eng) => Some(eng)
    None =>
      match
        @Objc2Runtime.msg_send_id_id(
          dh.as_object(),
          @Objc2Runtime.sel_register(b"createEngineWithLocality:"),
          @Foundation.NSString::of("Default").as_object(),
          @Objc2Runtime.Other,
        ) {
        Some(obj) => {
          let eng = @CoreHaptics.CHHapticEngine::from_object(obj)
          tvos_active_haptic_engines.set(idx, eng)
          Some(eng)
        }
        None => None
      }
  }
}

///|
fn tvos_play_controller_ahap(target_idx : Int32?, ahap_json : String) -> Bool {
  let (idx, dh) = match tvos_find_haptic_controller(target_idx) {
    Some(pair) => pair
    None => return false
  }
  let eng = match tvos_get_or_create_haptic_engine(idx, dh) {
    Some(e) => e
    None => return false
  }
  try {
    eng.start()
    let data = @Foundation.NSData::from_bytes(@utf8.encode(ahap_json))
    eng.play_pattern_from_data(data)
    true
  } catch {
    _ => false
  }
}

///|
fn tvos_stop_controller_haptics(idx : Int32) -> Bool {
  match tvos_active_haptic_engines.get(idx) {
    Some(eng) => {
      eng.stop(fn(_err) { () })
      tvos_active_haptic_engines.remove(idx)
      true
    }
    None => false
  }
}

///|
fn tvos_transient_ahap(intensity : Double, sharpness : Double) -> String {
  "{\"Version\":1.0,\"Pattern\":[{\"Event\":{\"Time\":0.0,\"EventType\":\"HapticTransient\",\"EventParameters\":[{\"ParameterID\":\"HapticIntensity\",\"ParameterValue\":\{intensity}},{\"ParameterID\":\"HapticSharpness\",\"ParameterValue\":\{sharpness}}]}}]}"
}

///|
fn tvos_continuous_ahap(
  intensity : Double,
  sharpness : Double,
  duration_sec : Double,
) -> String {
  let dur = if duration_sec <= 0.02 { 0.05 } else { duration_sec }
  "{\"Version\":1.0,\"Pattern\":[{\"Event\":{\"Time\":0.0,\"EventType\":\"HapticContinuous\",\"EventDuration\":\{dur},\"EventParameters\":[{\"ParameterID\":\"HapticIntensity\",\"ParameterValue\":\{intensity}},{\"ParameterID\":\"HapticSharpness\",\"ParameterValue\":\{sharpness}}]}}]}"
}

///|
pub struct TvOsHapticsDriver {
  priv headless : Bool
}

///|
pub fn TvOsHapticsDriver::new(headless~ : Bool = false) -> TvOsHapticsDriver {
  { headless, }
}

///|
pub impl @caps_haptics.HapticsDriver for TvOsHapticsDriver with fn is_supported(
  self,
) {
  if self.headless {
    return true
  }
  tvos_find_haptic_controller(None) is Some(_)
}

///|
pub impl @caps_haptics.HapticsDriver for TvOsHapticsDriver with fn trigger(
  self,
  style,
) {
  if self.headless {
    return true
  }
  let (intensity, sharpness) = match style {
    Light => (0.35, 0.4)
    Medium => (0.65, 0.5)
    Heavy => (1.0, 0.7)
    Selection => (0.25, 0.8)
    Success => (0.7, 0.6)
    Warning => (0.85, 0.3)
    Error => (1.0, 0.9)
  }
  tvos_play_controller_ahap(None, tvos_transient_ahap(intensity, sharpness))
}
