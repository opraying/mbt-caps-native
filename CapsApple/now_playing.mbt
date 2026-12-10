///|
/// Shared Apple-family implementation of `opraying/caps/NowPlaying`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).
pub struct AppleNowPlayingDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_now_playing.NowPlayingDriver
  mut remote_wired : Bool
  command_tokens : Array[@Foundation.NSObject]
  listeners : Array[(@caps_now_playing.MediaRemoteCommand) -> Unit]
}

///|
pub fn AppleNowPlayingDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleNowPlayingDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_now_playing.MemoryNowPlayingDriver::new(),
    remote_wired: false,
    command_tokens: [],
    listeners: [],
  }
}

///|
fn AppleNowPlayingDriver::is_native_active(
  self : AppleNowPlayingDriver,
) -> Bool {
  !self.headless && self.runtime_available
}

///|
fn AppleNowPlayingDriver::dispatch_command(
  self : AppleNowPlayingDriver,
  cmd : @caps_now_playing.MediaRemoteCommand,
) -> Unit {
  for cb in self.listeners {
    cb(cmd)
  }
}

///|
fn AppleNowPlayingDriver::ensure_remote_center(
  self : AppleNowPlayingDriver,
) -> Unit {
  if !self.is_native_active() || self.remote_wired {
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
  let seek_cmd = center.change_playback_position_command().as_mpremotecommand()
  seek_cmd.set_enabled(true)
  self.command_tokens.push(
    seek_cmd.add_target_with_handler(fn(ev) {
      match @MediaPlayer.MPChangePlaybackPositionCommandEvent::cast(ev) {
        Some(pos_ev) =>
          self.dispatch_command(
            @caps_now_playing.MediaRemoteCommand::SeekTo(pos_ev.position_time()),
          )
        None => ()
      }
      ok
    }),
  )
  let fwd_cmd = center.skip_forward_command().as_mpremotecommand()
  fwd_cmd.set_enabled(true)
  self.command_tokens.push(
    fwd_cmd.add_target_with_handler(fn(ev) {
      match @MediaPlayer.MPSkipIntervalCommandEvent::cast(ev) {
        Some(skip_ev) =>
          self.dispatch_command(
            @caps_now_playing.MediaRemoteCommand::SkipForward(
              skip_ev.interval(),
            ),
          )
        None => ()
      }
      ok
    }),
  )
  let back_cmd = center.skip_backward_command().as_mpremotecommand()
  back_cmd.set_enabled(true)
  self.command_tokens.push(
    back_cmd.add_target_with_handler(fn(ev) {
      match @MediaPlayer.MPSkipIntervalCommandEvent::cast(ev) {
        Some(skip_ev) =>
          self.dispatch_command(
            @caps_now_playing.MediaRemoteCommand::SkipBackward(
              skip_ev.interval(),
            ),
          )
        None => ()
      }
      ok
    }),
  )
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AppleNowPlayingDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  self.runtime_available
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AppleNowPlayingDriver with fn set_info(
  self,
  info,
) {
  if self.headless {
    return self.fallback.set_info(info)
  }
  if !self.runtime_available {
    return false
  }
  let dict = @Foundation.NSMutableDictionary::new()
  match @MediaPlayer.mp_media_item_property_title() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::new_with_string(info.title).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_artist() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::new_with_string(info.artist).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_album_title() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSString::new_with_string(info.album).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_media_item_property_playback_duration() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(info.duration_sec).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_now_playing_info_property_elapsed_playback_time() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(info.position_sec).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  match @MediaPlayer.mp_now_playing_info_property_playback_rate() {
    Some(k) =>
      dict.set_object_for_key(
        @Foundation.NSNumber::new_with_double(info.playback_rate).as_nsobject(),
        @Foundation.NSString::new_with_string(k).as_nsobject(),
      )
    None => ()
  }
  let center = @MediaPlayer.MPNowPlayingInfoCenter::default_center()
  center.set_now_playing_info(Some(dict.as_nsdictionary()))
  center.set_playback_state(
    if info.is_playing {
      @MediaPlayer.MPNowPlayingPlaybackState::playing()
    } else {
      @MediaPlayer.MPNowPlayingPlaybackState::paused()
    },
  )
  true
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AppleNowPlayingDriver with fn clear(
  self,
) {
  if self.headless {
    self.fallback.clear()
    return
  }
  if !self.runtime_available {
    return
  }
  let center = @MediaPlayer.MPNowPlayingInfoCenter::default_center()
  center.set_now_playing_info(None)
  center.set_playback_state(@MediaPlayer.MPNowPlayingPlaybackState::stopped())
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AppleNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  if self.headless {
    self.fallback.on_command(cb)
    return
  }
  if !self.runtime_available {
    return
  }
  self.listeners.push(cb)
  self.ensure_remote_center()
}

// ============================================================================
// 9. Vision (`Vision`: VNImageRequestHandler / Barcodes / OCR / Faces)
// ============================================================================

///|
