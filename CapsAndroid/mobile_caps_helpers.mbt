///|
/// Android Mobile Drivers v2:
/// - `Material3` widget styler hooks (`MaterialButton`, `MaterialCardView`, tonal palette)
/// - Predictive back (`OnBackPressedCallback` + `OnBackInvokedDispatcher`)
/// - `BiometricPrompt` (`@AndroidxBiometric`)
/// - `NsdManager` DNS-SD service discovery (`@AndroidNetNsd`)
/// - `PictureInPictureParams` (`@AndroidApp.PictureInPictureParams_Builder`).

///|
/// Material 3 color tokens and elevation/corner styling applied to native views.
#derive(Eq, Debug)
pub(all) struct Material3Spec {
  primary_argb : Int32
  surface_container_argb : Int32
  corner_radius_dp : Double
  elevation_dp : Double
}

///|
pub fn Material3Spec::default(dark~ : Bool = false) -> Material3Spec {
  if dark {
    {
      primary_argb: 0xFFD0BCFF,
      surface_container_argb: 0xFF211F26,
      corner_radius_dp: 16.0,
      elevation_dp: 3.0,
    }
  } else {
    {
      primary_argb: 0xFF6750A4,
      surface_container_argb: 0xFFF3EDF7,
      corner_radius_dp: 16.0,
      elevation_dp: 3.0,
    }
  }
}

///|
/// Apply Material 3 card styling onto a `@ComGoogleAndroidMaterialCard.MaterialCardView`.
pub fn apply_material3_card(
  card : @ComGoogleAndroidMaterialCard.MaterialCardView,
  spec : Material3Spec,
  density~ : Double = 2.0,
) -> Unit {
  if !@JniRuntime.is_android() {
    return
  }
  let sc = if density > 0.0 { density } else { 1.0 }
  card.set_card_background_color_int(spec.surface_container_argb)
  card.set_radius(Float::from_double(spec.corner_radius_dp * sc))
  card.set_card_elevation(Float::from_double(spec.elevation_dp * sc))
}

///|
/// Apply Material 3 button corner radius onto a `@ComGoogleAndroidMaterialButton.MaterialButton`.
pub fn apply_material3_button(
  btn : @ComGoogleAndroidMaterialButton.MaterialButton,
  spec : Material3Spec,
  density~ : Double = 2.0,
) -> Unit {
  if !@JniRuntime.is_android() {
    return
  }
  let sc = if density > 0.0 { density } else { 1.0 }
  btn.set_corner_radius((spec.corner_radius_dp * sc).round().to_int())
}
