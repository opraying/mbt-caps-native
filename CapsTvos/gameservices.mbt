///|
/// Platform implementation of `opraying/caps/GameServices` (`TvOsGameServicesDriver`)
/// delegating to shared `@apple_common.AppleGameServicesDriver` (`GameKit`:
/// `GKLocalPlayer`, `GKAchievement`, `GKLeaderboard`, `GKAccessPoint`).

///|
pub struct TvOsGameServicesDriver {
  priv inner : @apple_common.AppleGameServicesDriver
}

///|
pub fn TvOsGameServicesDriver::new(
  headless~ : Bool = false,
) -> TvOsGameServicesDriver {
  { inner: @apple_common.AppleGameServicesDriver::new(headless~), }
}

///|
pub fn TvOsGameServicesDriver::is_gamekit_authenticated(
  self : TvOsGameServicesDriver,
) -> Bool {
  self.inner.is_gamekit_authenticated()
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn is_available(
  self,
) {
  @caps_gameservices.GameServicesDriver::is_available(self.inner)
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn authenticate(
  self,
) {
  @caps_gameservices.GameServicesDriver::authenticate(self.inner)
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn report_achievement(
  self,
  id,
  percent,
) {
  @caps_gameservices.GameServicesDriver::report_achievement(
    self.inner,
    id,
    percent,
  )
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn submit_score(
  self,
  board,
  score,
) {
  @caps_gameservices.GameServicesDriver::submit_score(self.inner, board, score)
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn load_scores(
  self,
  board,
  scope,
  span,
  limit,
) {
  @caps_gameservices.GameServicesDriver::load_scores(
    self.inner,
    board,
    scope,
    span,
    limit,
  )
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn show_achievements_overlay(
  self,
) {
  @caps_gameservices.GameServicesDriver::show_achievements_overlay(self.inner)
}

///|
pub impl @caps_gameservices.GameServicesDriver for TvOsGameServicesDriver with fn show_leaderboard_overlay(
  self,
  board,
) {
  @caps_gameservices.GameServicesDriver::show_leaderboard_overlay(
    self.inner,
    board,
  )
}
