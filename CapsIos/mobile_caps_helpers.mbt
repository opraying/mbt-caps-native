///|
/// iOS Mobile Drivers v2:
/// - `UIScreenEdgePanGestureRecognizer` interactive pop progress hook
/// - `AVPictureInPictureController` (`@AVKit`)
/// - `IosBiometricsDriver` (`@LocalAuthentication.LAContext`)
/// - `IosCameraDriver` (`@AVFoundation.AVCaptureDevice` + `@PhotosUI.PHPickerConfiguration`).

///|
/// Progress payload emitted by iOS interactive left-edge back gesture.
#derive(Eq, Debug)
pub(all) struct IosEdgePopProgress {
  progress : Double
  velocity_x : Double
  ended : Bool
  committed : Bool
}

///|
/// Compute normalized `[0.0, 1.0]` swipe-back progress and commit decision.
pub fn compute_edge_pop_progress(
  dx : Double,
  vx : Double,
  width : Double,
  ended : Bool,
) -> IosEdgePopProgress {
  let w = if width > 1.0 { width } else { 375.0 }
  let raw = dx / w
  let progress = if raw < 0.0 { 0.0 } else if raw > 1.0 { 1.0 } else { raw }
  let committed = ended && (progress >= 0.45 || vx >= 500.0)
  { progress, velocity_x: vx, ended, committed, }
}

///|
/// Attach a `UIScreenEdgePanGestureRecognizer` (left edge) onto `view` and invoke
/// `on_progress` as the gesture updates/ends/cancels. Safe no-op when UIKit is absent.
pub fn attach_ios_edge_pop_gesture(
  view : @UIKit.UIView,
  on_progress : (IosEdgePopProgress) -> Unit,
) -> @Objc2Runtime.Subscription {
  if !@UIKit.is_uikit_available() {
    return @Objc2Runtime.Subscription::empty()
  }
  let recognizer = @UIKit.UIScreenEdgePanGestureRecognizer::new()
  recognizer.set_edges(@UIKit.UI_RECT_EDGE_LEFT)
  let weak_view = @Objc2Runtime.WeakRef::new(view)
  let action_sub = recognizer
    .as_uigesturerecognizer()
    .on_action(fn(gr) {
      guard weak_view.get() is Some(v) else { return }
      let pan = @UIKit.UIScreenEdgePanGestureRecognizer::from_object(
        gr.as_object(),
      )
      let upan = pan.as_uipangesturerecognizer()
      let st = gr.state()
      let pt = upan.translation_in_view(Some(v))
      let vel = upan.velocity_in_view(Some(v))
      let w = v.bounds().size.width
      let cancelled_or_failed = st ==
        @UIKit.UIGestureRecognizerState::cancelled() ||
        st == @UIKit.UIGestureRecognizerState::failed()
      let ended = st == @UIKit.UIGestureRecognizerState::ended() ||
        cancelled_or_failed
      let p = compute_edge_pop_progress(pt.x, vel.x, w, ended)
      if cancelled_or_failed {
        on_progress({ ..p, committed: false, ended: true, })
      } else {
        on_progress(p)
      }
    })
  view.add_gesture_recognizer(recognizer.as_uigesturerecognizer())
  let rec_ref : Ref[@UIKit.UIScreenEdgePanGestureRecognizer?] = {
    val: Some(recognizer),
  }
  @Objc2Runtime.Subscription::new(fn() {
    action_sub.cancel()
    match rec_ref.val {
      Some(r) => {
        rec_ref.val = None
        let gr = r.as_uigesturerecognizer()
        gr.set_enabled(false)
        match weak_view.get() {
          Some(v) => v.remove_gesture_recognizer(gr)
          None => ()
        }
      }
      None => ()
    }
  })
}
