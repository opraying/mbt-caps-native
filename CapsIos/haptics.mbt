///|
/// Platform implementation of `opraying/caps/Haptics` (`IosHapticsDriver`) over
/// UIKit `UIImpactFeedbackGenerator`, `UINotificationFeedbackGenerator`, and
/// `UISelectionFeedbackGenerator`.

///|
pub struct IosHapticsDriver {
  priv headless : Bool
}

///|
pub fn IosHapticsDriver::new(headless~ : Bool = false) -> IosHapticsDriver {
  { headless, }
}

///|
pub impl @caps_haptics.HapticsDriver for IosHapticsDriver with fn is_supported(
  self,
) {
  if self.headless {
    return true
  }
  @UIKit.is_uikit_available() &&
  @UIKit.UIImpactFeedbackGenerator::static_class() is Some(_)
}

///|
pub impl @caps_haptics.HapticsDriver for IosHapticsDriver with fn trigger(
  self,
  style,
) {
  if self.headless {
    return true
  }
  if !@UIKit.is_uikit_available() {
    return false
  }
  match style {
    Light =>
      @UIKit.UIImpactFeedbackGenerator::trigger(
        @UIKit.UIImpactFeedbackStyle::light(),
      )
    Medium =>
      @UIKit.UIImpactFeedbackGenerator::trigger(
        @UIKit.UIImpactFeedbackStyle::medium(),
      )
    Heavy =>
      @UIKit.UIImpactFeedbackGenerator::trigger(
        @UIKit.UIImpactFeedbackStyle::heavy(),
      )
    Selection => @UIKit.UISelectionFeedbackGenerator::trigger()
    Success =>
      @UIKit.UINotificationFeedbackGenerator::trigger(
        @UIKit.UINotificationFeedbackType::success(),
      )
    Warning =>
      @UIKit.UINotificationFeedbackGenerator::trigger(
        @UIKit.UINotificationFeedbackType::warning(),
      )
    Error =>
      @UIKit.UINotificationFeedbackGenerator::trigger(
        @UIKit.UINotificationFeedbackType::error(),
      )
  }
}
