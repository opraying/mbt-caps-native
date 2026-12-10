///|
/// Android In-App Purchases (`Google Play Billing` via `@ComAndroidBillingclientApi`)
/// and Push Notifications / Notification Channels (`NotificationManager` + FCM/OEM bridge),
/// with deterministic host/headless memory fallbacks.

///|
fn iap_product_type_str(kind : @caps_iap.IapProductKind) -> String {
  match kind {
    Subscription => @ComAndroidBillingclientApi.BillingClient_ProductType_SUBS
    Consumable | NonConsumable =>
      @ComAndroidBillingclientApi.BillingClient_ProductType_INAPP
  }
}

///|
fn parse_billing_purchase(
  p : @ComAndroidBillingclientApi.Purchase,
) -> @caps_iap.IapPurchase {
  let prods = p.get_products()
  let prod_id = if prods.size() > 0 {
    match prods.get(0) {
      Some(js) => js.to_string()
      None => ""
    }
  } else {
    ""
  }
  let state = match p.get_purchase_state() {
    s if s == @ComAndroidBillingclientApi.Purchase_PurchaseState_PURCHASED =>
      @caps_iap.IapPurchaseState::Purchased
    s if s == @ComAndroidBillingclientApi.Purchase_PurchaseState_PENDING =>
      @caps_iap.IapPurchaseState::Pending
    _ => @caps_iap.IapPurchaseState::Cancelled
  }
  {
    product_id: prod_id,
    purchase_token: p.get_purchase_token(),
    order_id: p.get_order_id(),
    acknowledged: p.is_acknowledged(),
    state,
  }
}
