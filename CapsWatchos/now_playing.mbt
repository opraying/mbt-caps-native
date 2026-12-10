///|
/// Platform implementation of `opraying/caps/NowPlaying` (WatchOsNowPlayingDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsNowPlayingDriver {
  mut remote_wired : Bool
  command_tokens : Array[@Foundation.NSObject]
  listeners : Array[(@caps_now_playing.MediaRemoteCommand) -> Unit]
}

///|
pub fn WatchOsNowPlayingDriver::new() -> WatchOsNowPlayingDriver {
  { remote_wired: false, command_tokens: [], listeners: [], }
}

///|
fn WatchOsNowPlayingDriver::dispatch_command(
  self : WatchOsNowPlayingDriver,
  cmd : @caps_now_playing.MediaRemoteCommand,
) -> Unit {
  for cb in self.listeners {
    cb(cmd)
  }
}

///|
fn WatchOsNowPlayingDriver::ensure_remote_center(
  self : WatchOsNowPlayingDriver,
) -> Unit {
  if self.remote_wired ||
    @MediaPlayer.MPRemoteCommandCenter::static_class() is None {
    return
  }
  self.remote_wired = true
  let center = @MediaPlayer.MPRemoteCommandCenter::shared_command_center()
  let ok = @MediaPlayer.MPRemoteCommandHandlerStatus::success()
  let play_cmd = center.play_command()
  play_cmd.set_enabled(true)
  self.command_tokens.push(
    play_cmd.add_target_with_handler(fn(_ev) {
      self.dispatch_command(@caps_now_playing.MediaRemoteCommand::Play)
      ok
    }),
  )
  let pause_cmd = center.pause_command()
  pause_cmd.set_enabled(true)
  self.command_tokens.push(
    pause_cmd.add_target_with_handler(fn(_ev) {
      self.dispatch_command(@caps_now_playing.MediaRemoteCommand::Pause)
      ok
    }),
  )
  let toggle_cmd = center.toggle_play_pause_command()
  toggle_cmd.set_enabled(true)
  self.command_tokens.push(
    toggle_cmd.add_target_with_handler(fn(_ev) {
      self.dispatch_command(
        @caps_now_playing.MediaRemoteCommand::TogglePlayPause,
      )
      ok
    }),
  )
  let next_cmd = center.next_track_command()
  next_cmd.set_enabled(true)
  self.command_tokens.push(
    next_cmd.add_target_with_handler(fn(_ev) {
      self.dispatch_command(@caps_now_playing.MediaRemoteCommand::NextTrack)
      ok
    }),
  )
  let prev_cmd = center.previous_track_command()
  prev_cmd.set_enabled(true)
  self.command_tokens.push(
    prev_cmd.add_target_with_handler(fn(_ev) {
      self.dispatch_command(@caps_now_playing.MediaRemoteCommand::PreviousTrack)
      ok
    }),
  )
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WatchOsNowPlayingDriver with fn is_supported(
  _self,
) {
  @MediaPlayer.MPNowPlayingInfoCenter::static_class() is Some(_)
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WatchOsNowPlayingDriver with fn set_info(
  _self,
  info,
) {
  if @MediaPlayer.MPNowPlayingInfoCenter::static_class() is None {
    return false
  }
  let dict = @Foundation.NSMutableDictionary::new()
  match @MediaPlayer.mp_media_item_property_title() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::of(info.title).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_artist() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::of(info.artist).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_album_title() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::of(info.album).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_playback_duration() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(info.duration_sec).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_now_playing_info_property_elapsed_playback_time() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(info.position_sec).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_now_playing_info_property_playback_rate() {
    Some(k) => {
      let rate = if info.is_playing { info.playback_rate } else { 0.0 }
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(rate).as_nsobject(),
        @Foundation.NSString::of(k).as_nsobject(),
      )
    }
    None => ()
  }
  let center = @MediaPlayer.MPNowPlayingInfoCenter::default_center()
  center.set_now_playing_info(Some(dict.as_nsdictionary()))
  true
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WatchOsNowPlayingDriver with fn clear(
  _self,
) {
  if @MediaPlayer.MPNowPlayingInfoCenter::static_class() is None {
    return
  }
  @MediaPlayer.MPNowPlayingInfoCenter::default_center().set_now_playing_info(
    None,
  )
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WatchOsNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  self.ensure_remote_center()
  self.listeners.push(cb)
}

// ============================================================================
// 12. Biometrics & Keychain (`Security` Keychain + honest Biometrics unavailable)
// ============================================================================

///|
