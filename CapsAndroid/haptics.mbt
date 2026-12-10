///|
/// Platform implementation of `opraying/caps/Haptics` (AndroidHapticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidHapticsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_haptics.MemoryHapticsDriver
}

///|
pub fn AndroidHapticsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidHapticsDriver {
  {
    headless,
    context,
    mem: @caps_haptics.MemoryHapticsDriver::new(supported=true),
  }
}

///|
fn AndroidHapticsDriver::effective_context(
  self : AndroidHapticsDriver,
) -> @AndroidContent.Context? {
  match self.context {
    Some(c) => Some(c)
    None => get_android_context()
  }
}

///|
pub impl @caps_haptics.HapticsDriver for AndroidHapticsDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_haptics.HapticsDriver::is_supported(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.effective_context() {
    Some(ctx) => @AndroidContent.has_vibrator(ctx)
    None => false
  }
}

///|
pub impl @caps_haptics.HapticsDriver for AndroidHapticsDriver with fn trigger(
  self,
  style,
) {
  if self.headless {
    return @caps_haptics.HapticsDriver::trigger(self.mem, style)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.effective_context() {
    Some(ctx) => {
      let effect = match style {
        Light | Selection => @AndroidOs.VibrationEffect_EFFECT_TICK
        Medium | Success => @AndroidOs.VibrationEffect_EFFECT_CLICK
        Heavy | Error => @AndroidOs.VibrationEffect_EFFECT_HEAVY_CLICK
        Warning => @AndroidOs.VibrationEffect_EFFECT_DOUBLE_CLICK
      }
      if @AndroidContent.vibrate_predefined(ctx, effect) {
        true
      } else {
        @AndroidContent.vibrate_one_shot(ctx, 18L)
      }
    }
    None => false
  }
}

///|
/// Android share sheet, mail/SMS composer, Chrome Custom Tabs in-app browser,
/// and inbound share queue driver over `opraying/jni`.
