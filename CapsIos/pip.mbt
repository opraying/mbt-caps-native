///|
/// Platform implementation of `opraying/caps` (pip) (IosPipController).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Picture-in-Picture controller wrapper over `@AVKit.AVPictureInPictureController`.
pub struct IosPipController {
  headless : Bool
  mut controller : @AVKit.AVPictureInPictureController?
}

///|
pub fn IosPipController::new(headless~ : Bool = false) -> IosPipController {
  { headless, controller: None, }
}

///|
pub fn IosPipController::is_supported(self : IosPipController) -> Bool {
  if self.headless || !@UIKit.is_uikit_available() {
    false
  } else {
    @AVKit.AVPictureInPictureController::is_picture_in_picture_supported()
  }
}

///|
pub fn IosPipController::attach_player(
  self : IosPipController,
  player : @AVFoundation.AVPlayer,
) -> Bool {
  if !self.is_supported() {
    return false
  }
  let layer = @AVFoundation.AVPlayerLayer::player_layer_with_player(
    Some(player),
  )
  match
    @AVKit.AVPictureInPictureController::alloc().init_with_player_layer(layer) {
    Some(pip) => {
      self.controller = Some(pip)
      true
    }
    None => false
  }
}

///|
pub fn IosPipController::start(self : IosPipController) -> Bool {
  match self.controller {
    Some(pip) => {
      pip.start_picture_in_picture()
      true
    }
    None => false
  }
}

///|
pub fn IosPipController::stop(self : IosPipController) -> Unit {
  match self.controller {
    Some(pip) => pip.stop_picture_in_picture()
    None => ()
  }
}

///|
/// iOS Face ID / Touch ID driver over `@LocalAuthentication.LAContext`.
