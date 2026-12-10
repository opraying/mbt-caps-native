///|
/// Platform implementation of `opraying/caps/NowPlaying` (AndroidNowPlayingDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidNowPlayingDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_now_playing.MemoryNowPlayingDriver
  priv mut session : @AndroidMediaSession.MediaSession?
}

///|
pub fn AndroidNowPlayingDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidNowPlayingDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_now_playing.MemoryNowPlayingDriver::new(supported=true),
    session: None,
  }
}

///|
fn AndroidNowPlayingDriver::ensure_session(
  self : AndroidNowPlayingDriver,
) -> @AndroidMediaSession.MediaSession? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match self.session {
    Some(s) => Some(s)
    None =>
      match resolve_android_context(self.context, self.activity) {
        Some(ctx) => {
          let s = @AndroidMediaSession.MediaSession::new(ctx, "app-now-playing")
          s.set_flags(
            @AndroidMediaSession.MediaSession_FLAG_HANDLES_MEDIA_BUTTONS |
            @AndroidMediaSession.MediaSession_FLAG_HANDLES_TRANSPORT_CONTROLS,
          )
          self.session = Some(s)
          Some(s)
        }
        None => None
      }
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AndroidNowPlayingDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_now_playing.NowPlayingDriver::is_supported(self.mem)
  }
  @JniRuntime.is_android() &&
  resolve_android_context(self.context, self.activity) is Some(_)
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AndroidNowPlayingDriver with fn set_info(
  self,
  info,
) {
  if self.headless {
    return @caps_now_playing.NowPlayingDriver::set_info(self.mem, info)
  }
  match self.ensure_session() {
    Some(session) => {
      let mb = @AndroidMedia.MediaMetadata_Builder::new()
      ignore(
        mb.put_string(
          @AndroidMedia.MediaMetadata_METADATA_KEY_TITLE,
          info.title,
        ),
      )
      ignore(
        mb.put_string(
          @AndroidMedia.MediaMetadata_METADATA_KEY_ARTIST,
          info.artist,
        ),
      )
      ignore(
        mb.put_string(
          @AndroidMedia.MediaMetadata_METADATA_KEY_ALBUM,
          info.album,
        ),
      )
      ignore(
        mb.put_long(
          @AndroidMedia.MediaMetadata_METADATA_KEY_DURATION,
          (info.duration_sec * 1000.0).to_int64(),
        ),
      )
      match mb.build() {
        Some(meta) => session.set_metadata(Some(meta.as_jobject()))
        None => ()
      }
      let pb = @AndroidMediaSession.PlaybackState_Builder::new()
      let state_code = if info.is_playing {
        @AndroidMediaSession.PlaybackState_STATE_PLAYING
      } else {
        @AndroidMediaSession.PlaybackState_STATE_PAUSED
      }
      ignore(
        pb.set_actions(
          @AndroidMediaSession.PlaybackState_ACTION_PLAY |
          @AndroidMediaSession.PlaybackState_ACTION_PAUSE |
          @AndroidMediaSession.PlaybackState_ACTION_PLAY_PAUSE |
          @AndroidMediaSession.PlaybackState_ACTION_SKIP_TO_NEXT |
          @AndroidMediaSession.PlaybackState_ACTION_SKIP_TO_PREVIOUS |
          @AndroidMediaSession.PlaybackState_ACTION_SEEK_TO,
        ),
      )
      ignore(
        pb.set_state(
          state_code,
          (info.position_sec * 1000.0).to_int64(),
          Float::from_double(info.playback_rate),
        ),
      )
      session.set_playback_state(pb.build())
      session.set_active(true)
      true
    }
    None => false
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AndroidNowPlayingDriver with fn clear(
  self,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::clear(self.mem)
    return
  }
  match self.session {
    Some(session) => {
      session.set_active(false)
      session.set_metadata(None)
    }
    None => ()
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for AndroidNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::on_command(self.mem, cb)
  }
}

// ============================================================================
// 9. AndroidVisionDriver (ML Kit / Bitmap analysis bridge + Memory fallback)
// ============================================================================

///|
