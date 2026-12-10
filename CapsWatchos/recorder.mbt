///|
/// Platform implementation of `opraying/caps/Recorder` (WatchOsUnsupportedRecorderDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedRecorderDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedRecorderDriver::new() -> WatchOsUnsupportedRecorderDriver {
  { _unused: (), }
}

///|
pub impl @caps_recorder.RecorderDriver for WatchOsUnsupportedRecorderDriver with fn start_audio_recording(
  _self,
  _spec,
) {
  Err("continuous WAV recorder pipeline is unavailable on watchOS")
}

///|
pub impl @caps_recorder.RecorderDriver for WatchOsUnsupportedRecorderDriver with fn stop_audio_recording(
  _self,
) {
  Err("continuous WAV recorder pipeline is unavailable on watchOS")
}

///|
pub impl @caps_recorder.RecorderDriver for WatchOsUnsupportedRecorderDriver with fn audio_recording_state(
  _self,
) {
  @caps_recorder.AudioRecordingState::Idle
}

///|
pub impl @caps_recorder.RecorderDriver for WatchOsUnsupportedRecorderDriver with fn begin_video_export(
  _self,
  _spec,
) {
  Err("video recording/export is unavailable on watchOS")
}

///|
