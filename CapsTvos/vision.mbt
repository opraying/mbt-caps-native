///|
/// Platform implementation of `opraying/caps/Vision` (TvOsVisionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsVisionDriver {
  priv mem : @caps_vision.MemoryVisionDriver?
}

///|
pub fn TvOsVisionDriver::new(headless~ : Bool = false) -> TvOsVisionDriver {
  let mem = if headless {
    Some(@caps_vision.MemoryVisionDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_vision.VisionDriver for TvOsVisionDriver with fn is_supported(
  self,
) {
  match self.mem {
    Some(m) => @caps_vision.VisionDriver::is_supported(m)
    None => @Vision.VNImageRequestHandler::static_class() is Some(_)
  }
}

///|
pub impl @caps_vision.VisionDriver for TvOsVisionDriver with fn analyze_image(
  self,
  image_bytes,
  mime_type,
) {
  match self.mem {
    Some(m) =>
      return @caps_vision.VisionDriver::analyze_image(m, image_bytes, mime_type)
    None => ()
  }
  ignore(mime_type)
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
          symbology: tvos_vision_symbology(obs.symbology()),
          payload: obs.payload_string_value().unwrap_or(""),
          bounds: tvos_vision_rect_from_cg(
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
            bounds: tvos_vision_rect_from_cg(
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
          bounds: tvos_vision_rect_from_cg(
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
pub impl @caps_vision.VisionDriver for TvOsVisionDriver with fn scan_barcodes(
  self,
  image_bytes,
  symbologies,
) {
  match self.mem {
    Some(m) =>
      return @caps_vision.VisionDriver::scan_barcodes(
        m, image_bytes, symbologies,
      )
    None => ()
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
        let sym = tvos_vision_symbology(obs.symbology())
        if symbologies.is_empty() || symbologies.contains(sym) {
          out.push({
            symbology: sym,
            payload: obs.payload_string_value().unwrap_or(""),
            bounds: tvos_vision_rect_from_cg(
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
// 10. TvOsImageEditDriver (Pure RGBA + `ImageIO` + `CoreGraphics` + `AVFoundation`)
// ============================================================================

///|
fn tvos_encode_cg_jpeg(
  image : @CoreGraphics.CGImage,
  quality : Int32,
) -> Bytes? {
  let q_clamped = if quality < 1 {
    1
  } else if quality > 100 {
    100
  } else {
    quality
  }
  let q_f = q_clamped.to_double() / 100.0
  let mut_data = match @CoreFoundation.cf_data_create_mutable(0L) {
    Some(d) => d
    None => return None
  }
  let uti_cf = match @CoreFoundation.cfstring_from_string("public.jpeg") {
    Some(s) => s
    None => return None
  }
  let props_opt = match
    (
      @ImageIO.k_cg_image_destination_lossy_compression_quality(),
      @CoreFoundation.cf_number_f64(q_f),
    ) {
    (Some(k), Some(n)) =>
      @CoreFoundation.cf_dictionary_from_pairs([(k, n.as_cftype())])
    _ => None
  }
  mut_data.with_raw(fn(md) {
    let dest = match
      uti_cf.with_raw(fn(u) {
        @ImageIO.cg_image_destination_create_with_data(md, u, 1UL, None)
      }) {
      Some(d) => d
      None => return None
    }
    let ok = dest.with_raw(fn(d) {
      match props_opt {
        Some(p) =>
          p.with_raw(fn(raw_p) {
            @ImageIO.cg_image_destination_add_image(d, image, Some(raw_p))
          })
        None => @ImageIO.cg_image_destination_add_image(d, image, None)
      }
      @ImageIO.cg_image_destination_finalize(d)
    })
    if ok {
      Some(@CoreFoundation.cf_data_to_bytes(md))
    } else {
      None
    }
  })
}

///|
fn tvos_encode_rgba_with_imageio(
  img : @caps_imageedit.RgbaImage,
  format : @caps_imageedit.ImageOutputFormat,
) -> Result[Bytes, String] {
  match format {
    @caps_imageedit.ImageOutputFormat::Png =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match
            cg.with_raw(fn(raw) {
              @ImageIO.cg_image_encode_to_bytes(raw, "public.png")
            }) {
            Some(bytes) => Ok(bytes)
            None => Ok(@caps_imageedit.encode_rgba_png(img))
          }
        None => Ok(@caps_imageedit.encode_rgba_png(img))
      }
    @caps_imageedit.ImageOutputFormat::Jpeg(quality) =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match cg.with_raw(fn(raw) { tvos_encode_cg_jpeg(raw, quality) }) {
            Some(bytes) => Ok(bytes)
            None => Err("ImageIO JPEG encoding failed")
          }
        None => Err("CoreGraphics failed to create CGImage for JPEG encoding")
      }
  }
}

///|
