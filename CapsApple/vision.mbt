///|
/// Shared Apple-family implementation of `opraying/caps/Vision`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).
pub struct AppleVisionDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_vision.VisionDriver
}

///|
pub fn AppleVisionDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleVisionDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_vision.MemoryVisionDriver::new(),
  }
}

///|
pub impl @caps_vision.VisionDriver for AppleVisionDriver with fn is_supported(
  self,
) {
  if self.headless {
    return self.fallback.is_supported()
  }
  self.runtime_available
}

///|
pub impl @caps_vision.VisionDriver for AppleVisionDriver with fn analyze_image(
  self,
  image_bytes,
  mime_type,
) {
  if self.headless {
    return self.fallback.analyze_image(image_bytes, mime_type)
  }
  if !self.runtime_available {
    return Err("Apple Vision framework unavailable")
  }
  if image_bytes.is_empty() {
    return Err("image_bytes must not be empty")
  }
  let data = @Foundation.NSData::from_bytes(image_bytes)
  let handler = @Vision.VNImageRequestHandler::new_with_data(
    data,
    options=@Foundation.NSDictionary::new(),
  )
  let barcode_req = @Vision.VNDetectBarcodesRequest::new()
  let text_req = @Vision.VNRecognizeTextRequest::new()
  let face_req = @Vision.VNDetectFaceRectanglesRequest::new()
  handler.perform([
    barcode_req.as_vnrequest(),
    text_req.as_vnrequest(),
    face_req.as_vnrequest(),
  ]) catch {
    err => return Err(err.to_string())
  }
  let barcodes : Array[@caps_vision.VisionBarcode] = []
  match barcode_req.results() {
    Some(arr) =>
      for obs in arr.iter() {
        barcodes.push({
          symbology: apple_vision_symbology(obs.symbology()),
          payload: obs.payload_string_value().unwrap_or(""),
          bounds: apple_vision_rect_from_cg(
            obs.as_vndetectedobjectobservation().bounding_box(),
          ),
        })
      }
    None => ()
  }
  let text_blocks : Array[@caps_vision.OcrTextBlock] = []
  match text_req.results() {
    Some(arr) =>
      for obs in arr.iter() {
        let cands = obs.top_candidates(1UL)
        for c in cands.iter() {
          text_blocks.push({
            text: c.string(),
            confidence: c.confidence(),
            bounds: apple_vision_rect_from_cg(
              obs.as_vndetectedobjectobservation().bounding_box(),
            ),
          })
          break
        }
      }
    None => ()
  }
  let faces : Array[@caps_vision.DetectedFace] = []
  match face_req.results() {
    Some(arr) =>
      for obs in arr.iter() {
        let roll_deg = match obs.roll() {
          Some(n) => n.double_value() * 180.0 / @math.PI
          None => 0.0
        }
        let yaw_deg = match obs.yaw() {
          Some(n) => n.double_value() * 180.0 / @math.PI
          None => 0.0
        }
        faces.push({
          bounds: apple_vision_rect_from_cg(
            obs.as_vndetectedobjectobservation().bounding_box(),
          ),
          roll_deg,
          yaw_deg,
        })
      }
    None => ()
  }
  Ok({ barcodes, text_blocks, faces, })
}

///|
pub impl @caps_vision.VisionDriver for AppleVisionDriver with fn scan_barcodes(
  self,
  image_bytes,
  symbologies,
) {
  if self.headless {
    return self.fallback.scan_barcodes(image_bytes, symbologies)
  }
  if !self.runtime_available {
    return Err("Apple Vision framework unavailable")
  }
  if image_bytes.is_empty() {
    return Err("image_bytes must not be empty")
  }
  let data = @Foundation.NSData::from_bytes(image_bytes)
  let handler = @Vision.VNImageRequestHandler::new_with_data(
    data,
    options=@Foundation.NSDictionary::new(),
  )
  let barcode_req = @Vision.VNDetectBarcodesRequest::new()
  handler.perform([barcode_req.as_vnrequest()]) catch {
    err => return Err(err.to_string())
  }
  let out : Array[@caps_vision.VisionBarcode] = []
  match barcode_req.results() {
    Some(arr) =>
      for obs in arr.iter() {
        let sym = apple_vision_symbology(obs.symbology())
        if symbologies.is_empty() || symbologies.contains(sym) {
          out.push({
            symbology: sym,
            payload: obs.payload_string_value().unwrap_or(""),
            bounds: apple_vision_rect_from_cg(
              obs.as_vndetectedobjectobservation().bounding_box(),
            ),
          })
        }
      }
    None => ()
  }
  Ok(out)
}

// ============================================================================
// 10. Gamepad (`GameController`: GCController / GCExtendedGamepad)
// ============================================================================

///|
