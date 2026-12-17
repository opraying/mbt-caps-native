///|
/// Shared Apple-family implementation of `opraying/caps/Video`
/// (AVFoundation `AVPlayer` transport + `AVAssetImageGenerator`
/// frame extraction). `headless` delegates to the memory driver,
/// matching the other Apple drivers.

///|
priv struct AppleVideoSource {
  player : @AVFoundation.AVPlayer
  generator : @AVFoundation.AVAssetImageGenerator
  info : @caps_video.VideoInfo
  looping : Bool
}

///|
pub struct AppleVideoDriver {
  headless : Bool
  mem : @caps_video.MemoryVideoDriver
  fb : &@caps_video.VideoDriver
  priv mut next_id : Int32
  priv sources : Map[Int32, AppleVideoSource]
  priv mut error : String
}

///|
pub fn AppleVideoDriver::new(
  headless~ : Bool = false,
) -> AppleVideoDriver {
  let mem = @caps_video.MemoryVideoDriver::new()
  {
    headless,
    mem,
    fb: mem,
    next_id: 1,
    sources: Map([]),
    error: "",
  }
}

///|
fn apple_video_fail(
  self : AppleVideoDriver,
  msg : String,
) -> Int32 {
  self.error = msg
  -1
}

///|
fn apple_video_url(
  self : AppleVideoDriver,
  src : @caps_video.VideoSource,
  id : Int32,
) -> @Foundation.NSURL? {
  match src {
    File(path) => Some(@Foundation.NSURL::file_path(path))
    Url(s) => @Foundation.NSURL::parse(s)
    Bytes(bytes) => {
      let path = "/tmp/caps-video-\{id}.mov"
      let data = @Foundation.NSData::data_with_bytes(
        bytes, length=bytes.length().to_uint64(),
      )
      ignore(data.write_to_file(path, atomically=true))
      Some(@Foundation.NSURL::file_path(path))
    }
  }
}

///|
fn apple_video_probe_frame(
  gen : @AVFoundation.AVAssetImageGenerator,
) -> (Int32, Int32, Bytes)? {
  try {
    let (cg, _actual) = gen.copy_cg_image_at_time_actual_time(
      @CoreMedia.CMTime::new(0L, 600),
    )
    cg.to_rgba_bytes(premultiplied=false, srgb=true)
  } catch {
    _ => None
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fb.is_supported()
  }
  true
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn backend_name(
  self,
) {
  if self.headless {
    return self.fb.backend_name()
  }
  "avfoundation"
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn last_error(
  self,
) {
  self.error
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn open_source(
  self,
  src,
) {
  if self.headless {
    return self.fb.open_source(src)
  }
  let id = self.next_id
  self.next_id += 1
  let url = match self.apple_video_url(src, id) {
    Some(u) => u
    None => return self.apple_video_fail("Video: invalid source URL")
  }
  let asset = @AVFoundation.AVURLAsset::url_asset_with_url(
    url, options=@Foundation.NSDictionary::new(),
  )
  let av_asset = asset.as_avasset()
  let duration = av_asset.duration().seconds()
  let generator = @AVFoundation.AVAssetImageGenerator::asset_image_generator_with_asset(
    av_asset,
  )
  generator.set_applies_preferred_track_transform(true)
  let (w, h, _first) = match apple_video_probe_frame(generator) {
    Some(frame) => frame
    None => return self.apple_video_fail("Video: cannot decode first frame")
  }
  let player = @AVFoundation.AVPlayer::player_with_url(url)
  self.sources[id] = {
    player,
    generator,
    info: { width: w, height: h, duration },
    looping: false,
  }
  id
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn close_source(
  self,
  id,
) {
  if self.headless {
    return self.fb.close_source(id)
  }
  if self.sources.get(id) is Some(_) {
    self.sources.remove(id)
    true
  } else {
    false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn info(
  self,
  id,
) {
  if self.headless {
    return self.fb.info(id)
  }
  match self.sources.get(id) {
    Some(s) => Some(s.info)
    None => None
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn play(
  self,
  id,
) {
  if self.headless {
    return self.fb.play(id)
  }
  match self.sources.get(id) {
    Some(s) => {
      if s.info.duration > 0.0 &&
        s.player.current_time().seconds() >= s.info.duration {
        s.player.seek_to_time(@CoreMedia.CMTime::new(0L, 600))
      }
      s.player.play()
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn pause(
  self,
  id,
) {
  if self.headless {
    return self.fb.pause(id)
  }
  match self.sources.get(id) {
    Some(s) => {
      s.player.pause()
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn seek_to(
  self,
  id,
  t,
) {
  if self.headless {
    return self.fb.seek_to(id, t)
  }
  match self.sources.get(id) {
    Some(s) => {
      let clamped = if t.is_nan() || t < 0.0 {
        0.0
      } else if s.info.duration > 0.0 && t > s.info.duration {
        s.info.duration
      } else {
        t
      }
      s.player.seek_to_time(
        @CoreMedia.CMTime::new((clamped * 600.0).to_int64(), 600),
      )
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn set_looping(
  self,
  id,
  on,
) {
  if self.headless {
    return self.fb.set_looping(id, on)
  }
  match self.sources.get(id) {
    Some(s) => {
      self.sources[id] = { ..s, looping: on }
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn set_muted(
  self,
  id,
  on,
) {
  if self.headless {
    return self.fb.set_muted(id, on)
  }
  match self.sources.get(id) {
    Some(s) => {
      s.player.set_muted(on)
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn set_volume(
  self,
  id,
  v,
) {
  if self.headless {
    return self.fb.set_volume(id, v)
  }
  match self.sources.get(id) {
    Some(s) => {
      let clamped = if v.is_nan() || v < 0.0 {
        0.0
      } else if v > 1.0 {
        1.0
      } else {
        v
      }
      s.player.set_volume(clamped)
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn current_time(
  self,
  id,
) {
  if self.headless {
    return self.fb.current_time(id)
  }
  match self.sources.get(id) {
    Some(s) => s.player.current_time().seconds()
    None => 0.0
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn is_playing(
  self,
  id,
) {
  if self.headless {
    return self.fb.is_playing(id)
  }
  match self.sources.get(id) {
    Some(s) => s.player.rate() != 0.0
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn is_ended(
  self,
  id,
) {
  if self.headless {
    return self.fb.is_ended(id)
  }
  match self.sources.get(id) {
    Some(s) =>
      !s.looping && s.info.duration > 0.0 &&
      s.player.current_time().seconds() >= s.info.duration
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for AppleVideoDriver with fn frame_rgba(
  self,
  id,
) {
  if self.headless {
    return self.fb.frame_rgba(id)
  }
  match self.sources.get(id) {
    Some(s) => {
      if s.looping && s.info.duration > 0.0 &&
        s.player.current_time().seconds() >= s.info.duration {
        s.player.seek_to_time(@CoreMedia.CMTime::new(0L, 600))
        s.player.play()
      }
      try {
        let (cg, _actual) = s.generator.copy_cg_image_at_time_actual_time(
          s.player.current_time(),
        )
        cg.to_rgba_bytes(premultiplied=false, srgb=true)
      } catch {
        _ => None
      }
    }
    None => None
  }
}
