///|
/// Platform implementation of `opraying/caps/Recorder` (TvOsUnsupportedRecorderDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedRecorderDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedRecorderDriver::new() -> TvOsUnsupportedRecorderDriver {
  { _pad: (), }
}

///|
pub impl @caps_recorder.RecorderDriver for TvOsUnsupportedRecorderDriver with fn start_audio_recording(
  _self,
  _spec,
) {
  Err("tvOS does not support local microphone audio recording")
}

///|
pub impl @caps_recorder.RecorderDriver for TvOsUnsupportedRecorderDriver with fn stop_audio_recording(
  _self,
) {
  Err("tvOS does not support local microphone audio recording")
}

///|
pub impl @caps_recorder.RecorderDriver for TvOsUnsupportedRecorderDriver with fn begin_video_export(
  _self,
  _spec,
) {
  Err("tvOS does not support local video recording/export")
}

///|
