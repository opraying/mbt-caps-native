///|
/// Platform implementation of `opraying/caps/GameServices` (WindowsGameServicesDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsGameServicesDriver {
  priv headless : Bool
  priv fallback : @caps_gameservices.MemoryGameServicesDriver
}

///|
pub fn WindowsGameServicesDriver::new(
  headless~ : Bool = false,
  available~ : Bool = false,
) -> WindowsGameServicesDriver {
  {
    headless,
    fallback: @caps_gameservices.MemoryGameServicesDriver::new(available~),
  }
}

///|
pub fn WindowsGameServicesDriver::headless(
  self : WindowsGameServicesDriver,
) -> Bool {
  self.headless
}

///|
pub fn WindowsGameServicesDriver::fallback(
  self : WindowsGameServicesDriver,
) -> @caps_gameservices.MemoryGameServicesDriver {
  self.fallback
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn authenticate(
  self,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::authenticate(self.fallback)
  } else {
    Err("Windows Xbox Live / Game Services provider is not yet bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn report_achievement(
  self,
  id,
  percent,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::report_achievement(
      self.fallback,
      id,
      percent,
    )
  } else {
    Err("Windows Xbox Live / Game Services provider is not yet bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn submit_score(
  self,
  board,
  score,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::submit_score(
      self.fallback,
      board,
      score,
    )
  } else {
    Err("Windows Xbox Live / Game Services provider is not yet bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn load_scores(
  self,
  board,
  scope,
  span,
  limit,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::load_scores(
      self.fallback,
      board,
      scope,
      span,
      limit,
    )
  } else {
    Err("Windows Xbox Live / Game Services provider is not yet bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn show_achievements_overlay(
  self,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::show_achievements_overlay(
      self.fallback,
    )
  } else {
    false
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WindowsGameServicesDriver with fn show_leaderboard_overlay(
  self,
  board,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::show_leaderboard_overlay(
      self.fallback,
      board,
    )
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 6. WindowsWebRtcDriver
// ---------------------------------------------------------------------------

///|
/// Windows `WebRtcDriver`. WebView2 hosts the Chromium WebRTC stack, so it is
/// available on a desktop session (`!headless`); the in-process fallback keeps
/// signaling state deterministic for tests.
