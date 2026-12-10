///|
/// Platform implementation of `opraying/caps/GameServices` (AndroidGameServicesDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidGameServicesDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_gameservices.MemoryGameServicesDriver
}

///|
pub fn AndroidGameServicesDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidGameServicesDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_gameservices.MemoryGameServicesDriver::new(available=true),
  }
}

///|
fn AndroidGameServicesDriver::live_ctx(
  self : AndroidGameServicesDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn is_available(
  self,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::is_available(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) =>
      android_game_services_provider.val is Some(_) &&
      android_has_play_services(ctx)
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn authenticate(
  self,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::authenticate(self.mem)
  }
  match self.live_ctx() {
    None => Err("Android Play Games Services requires Android JNI runtime")
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) => (p.authenticate)()
        None => Err("play_games_provider_not_registered")
      }
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn report_achievement(
  self,
  id,
  percent,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::report_achievement(
      self.mem,
      id,
      percent,
    )
  }
  match self.live_ctx() {
    None => Err("Android Play Games Services requires Android JNI runtime")
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) =>
          (p.report_achievement)(
            id,
            @caps_gameservices.AchievementProgress::from_percent(id, percent).percent,
          )
        None => Err("play_games_provider_not_registered")
      }
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn submit_score(
  self,
  board,
  score,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::submit_score(
      self.mem,
      board,
      score,
    )
  }
  match self.live_ctx() {
    None => Err("Android Play Games Services requires Android JNI runtime")
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) => (p.submit_score)(board, score)
        None => Err("play_games_provider_not_registered")
      }
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn load_scores(
  self,
  board,
  scope,
  span,
  max,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::load_scores(
      self.mem,
      board,
      scope,
      span,
      max,
    )
  }
  match self.live_ctx() {
    None => Err("Android Play Games Services requires Android JNI runtime")
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) => (p.load_scores)(board, scope, span, max)
        None => Err("play_games_provider_not_registered")
      }
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn show_achievements_overlay(
  self,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::show_achievements_overlay(
      self.mem,
    )
  }
  match self.live_ctx() {
    None => false
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) => (p.show_achievements)()
        None => false
      }
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AndroidGameServicesDriver with fn show_leaderboard_overlay(
  self,
  board,
) {
  if self.headless {
    return @caps_gameservices.GameServicesDriver::show_leaderboard_overlay(
      self.mem,
      board,
    )
  }
  match self.live_ctx() {
    None => false
    Some(_) =>
      match android_game_services_provider.val {
        Some(p) => (p.show_leaderboard)(board)
        None => false
      }
  }
}

// ============================================================================
// 6. AndroidWebRtcDriver
// ============================================================================

///|
/// Native WebRTC (libwebrtc / JNI) bridge. `signal(peer_id, op, payload)` is
/// invoked for every session operation after local state validation and returns
/// the op result (SDP for `create_offer` / `create_answer`, `""` otherwise).
pub(all) struct AndroidWebRtcNativeHook {
  signal : (String, String, String) -> Result[String, String]
  send_data : (String, String, @caps_webrtc.RtcDataMessage) -> Result[
    Unit,
    String,
  ]
}

///|
let android_webrtc_hook : Ref[AndroidWebRtcNativeHook?] = { val: None, }

///|
/// Registers (or detaches with `None`) the native WebRTC bridge.
pub fn set_android_webrtc_native_hook(hook : AndroidWebRtcNativeHook?) -> Unit {
  android_webrtc_hook.val = hook
}

///|
/// Peer / data-channel session driver. The session state machine lives in the
/// portable memory driver; on Android every transition is mirrored into the
/// native hook, which also supplies the real SDP.
