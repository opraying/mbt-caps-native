///|
/// Platform implementation of `opraying/caps/GameServices` (LinuxGameServicesDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxGameServicesDriver {
  priv headless : Bool
  priv fallback : @caps_gameservices.MemoryGameServicesDriver
}

///|
pub fn LinuxGameServicesDriver::new(
  headless~ : Bool = false,
  available~ : Bool = false,
) -> LinuxGameServicesDriver {
  {
    headless,
    fallback: @caps_gameservices.MemoryGameServicesDriver::new(available~),
  }
}

///|
pub fn LinuxGameServicesDriver::headless(
  self : LinuxGameServicesDriver,
) -> Bool {
  self.headless
}

///|
pub fn LinuxGameServicesDriver::fallback(
  self : LinuxGameServicesDriver,
) -> @caps_gameservices.MemoryGameServicesDriver {
  self.fallback
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn authenticate(
  self,
) {
  if self.headless {
    @caps_gameservices.GameServicesDriver::authenticate(self.fallback)
  } else {
    Err("Linux game services provider is not bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn report_achievement(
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
    Err("Linux game services provider is not bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn submit_score(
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
    Err("Linux game services provider is not bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn load_scores(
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
    Err("Linux game services provider is not bound")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn show_achievements_overlay(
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
pub impl @caps_gameservices.GameServicesDriver for LinuxGameServicesDriver with fn show_leaderboard_overlay(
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
// 6. LinuxWebRtcDriver
// ---------------------------------------------------------------------------

///|
/// Linux `WebRtcDriver`. WebKitGTK ships the WebRTC stack, so it is available on a
/// desktop session (`!headless`); the in-process fallback keeps signaling state
/// deterministic for tests.
