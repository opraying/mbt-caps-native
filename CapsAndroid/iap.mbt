///|
/// Platform implementation of `opraying/caps/Iap` (AndroidBillingDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Android Google Play Billing driver backed by `@ComAndroidBillingclientApi.BillingClient`.
pub struct AndroidBillingDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_iap.MemoryIapDriver
  priv mut client : @ComAndroidBillingclientApi.BillingClient?
  priv cached_details : Map[String, @ComAndroidBillingclientApi.ProductDetails]
  priv mut pending_purchase_cb : ((@caps_iap.IapPurchase) -> Unit)?
}

///|
pub fn AndroidBillingDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidBillingDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_iap.MemoryIapDriver::new(available=true),
    client: None,
    cached_details: Map([]),
    pending_purchase_cb: None,
  }
}

///|
pub fn AndroidBillingDriver::register_mock_product(
  self : AndroidBillingDriver,
  product : @caps_iap.IapProduct,
) -> Unit {
  self.mem.register_product(product)
}

///|
fn AndroidBillingDriver::effective_context(
  self : AndroidBillingDriver,
) -> @AndroidContent.Context? {
  match self.context {
    Some(c) => Some(c)
    None =>
      match self.activity {
        Some(a) => Some(a.as_context())
        None => get_android_context()
      }
  }
}

///|
fn AndroidBillingDriver::ensure_client(
  self : AndroidBillingDriver,
  on_ready : (@ComAndroidBillingclientApi.BillingClient?) -> Unit,
) -> Unit {
  if self.headless || !@JniRuntime.is_android() {
    on_ready(None)
    return
  }
  match self.client {
    Some(c) if c.is_ready() => {
      on_ready(Some(c))
      return
    }
    _ => ()
  }
  let ctx = match self.effective_context() {
    Some(c) => c
    None => {
      on_ready(None)
      return
    }
  }
  let purchases_proxy = @JniRuntime.implement(
    [b"com/android/billingclient/api/PurchasesUpdatedListener"],
    fn(name, args) {
      if name == "onPurchasesUpdated" && args.length() >= 1 {
        let code = match args[0] {
          Some(obj) =>
            @ComAndroidBillingclientApi.BillingResult::from_jobject(obj).get_response_code()
          None => -1
        }
        match self.pending_purchase_cb {
          Some(cb) => {
            self.pending_purchase_cb = None
            if code ==
              @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK &&
              args.length() >= 2 {
              match args[1] {
                Some(list_obj) => {
                  let list : @JavaUtil.List[
                    @ComAndroidBillingclientApi.Purchase,
                  ] = @JavaUtil.List::from_jobject(list_obj)
                  if list.size() > 0 {
                    match list.get(0) {
                      Some(p) => cb(parse_billing_purchase(p))
                      None =>
                        cb({
                          product_id: "",
                          purchase_token: "",
                          order_id: None,
                          acknowledged: false,
                          state: @caps_iap.IapPurchaseState::Cancelled,
                        })
                    }
                  } else {
                    cb({
                      product_id: "",
                      purchase_token: "",
                      order_id: None,
                      acknowledged: false,
                      state: @caps_iap.IapPurchaseState::Cancelled,
                    })
                  }
                }
                None =>
                  cb({
                    product_id: "",
                    purchase_token: "",
                    order_id: None,
                    acknowledged: false,
                    state: @caps_iap.IapPurchaseState::Cancelled,
                  })
              }
            } else {
              cb({
                product_id: "",
                purchase_token: "",
                order_id: None,
                acknowledged: false,
                state: @caps_iap.IapPurchaseState::Failed(
                  "Play Billing response code \{code}",
                ),
              })
            }
          }
          None => ()
        }
      }
      None
    },
  ) catch {
    _ => {
      on_ready(None)
      return
    }
  }
  let listener = @ComAndroidBillingclientApi.PurchasesUpdatedListener::from_jobject(
    purchases_proxy,
  )
  let client = @ComAndroidBillingclientApi.BillingClient::new_builder(ctx)
    .set_listener(listener)
    .enable_pending_purchases()
    .build()
  self.client = Some(client)

  let state_proxy = @JniRuntime.implement(
    [b"com/android/billingclient/api/BillingClientStateListener"],
    fn(name, args) {
      if name == "onBillingSetupFinished" && args.length() >= 1 {
        let ok = match args[0] {
          Some(obj) =>
            @ComAndroidBillingclientApi.BillingResult::from_jobject(obj).get_response_code() ==
            @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK
          None => false
        }
        on_ready(if ok { Some(client) } else { None })
      }
      None
    },
  ) catch {
    _ => {
      on_ready(None)
      return
    }
  }
  client.start_connection(
    @ComAndroidBillingclientApi.BillingClientStateListener::from_jobject(
      state_proxy,
    ),
  )
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn is_available(self) {
  if self.headless {
    return @caps_iap.IapDriver::is_available(self.mem)
  }
  @JniRuntime.is_android() && self.effective_context() is Some(_)
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn query_products(
  self,
  ids,
  kind,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::query_products(self.mem, ids, kind, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Google Play Billing requires Android JNI runtime"))
    return
  }
  self.ensure_client(fn(client_opt) {
    match client_opt {
      None => on_result(Err("Google Play BillingClient unavailable"))
      Some(client) => {
        let ptype = iap_product_type_str(kind)
        let jlist : @JavaUtil.ArrayList[
          @ComAndroidBillingclientApi.QueryProductDetailsParams_Product,
        ] = @JavaUtil.ArrayList::new()
        for id in ids {
          let prod = @ComAndroidBillingclientApi.QueryProductDetailsParams_Product::new_builder()
            .set_product_id(id)
            .set_product_type(ptype)
            .build()
          ignore(jlist.add(prod))
        }
        let params = @ComAndroidBillingclientApi.QueryProductDetailsParams::new_builder()
          .set_product_list(jlist)
          .build()
        let resp_proxy = @JniRuntime.implement(
          [b"com/android/billingclient/api/ProductDetailsResponseListener"],
          fn(name, args) {
            if name == "onProductDetailsResponse" && args.length() >= 2 {
              let code = match args[0] {
                Some(obj) =>
                  @ComAndroidBillingclientApi.BillingResult::from_jobject(obj).get_response_code()
                None => -1
              }
              if code !=
                @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK {
                on_result(Err("queryProductDetails failed: code \{code}"))
              } else {
                let out : Array[@caps_iap.IapProduct] = []
                match args[1] {
                  Some(list_obj) => {
                    let list : @JavaUtil.List[
                      @ComAndroidBillingclientApi.ProductDetails,
                    ] = @JavaUtil.List::from_jobject(list_obj)
                    let n = list.size()
                    for i = 0; i < n; i = i + 1 {
                      match list.get(i) {
                        Some(pd) => {
                          let pid = pd.get_product_id()
                          self.cached_details.set(pid, pd)
                          let (fprice, micros, curr) = match
                            pd.get_one_time_purchase_offer_details() {
                            Some(offer) =>
                              (
                                offer.get_formatted_price(),
                                offer.get_price_amount_micros(),
                                offer.get_price_currency_code(),
                              )
                            None => ("", 0L, "")
                          }
                          out.push({
                            id: pid,
                            title: pd.get_title(),
                            description: pd.get_description(),
                            formatted_price: fprice,
                            price_micros: micros,
                            currency_code: curr,
                            kind,
                          })
                        }
                        None => ()
                      }
                    }
                  }
                  None => ()
                }
                on_result(Ok(out))
              }
            }
            None
          },
        ) catch {
          err => {
            on_result(Err("Billing proxy error: \{err}"))
            return
          }
        }
        client.query_product_details_async(
          params,
          @ComAndroidBillingclientApi.ProductDetailsResponseListener::from_jobject(
            resp_proxy,
          ),
        )
      }
    }
  })
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn launch_purchase(
  self,
  product_id,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::launch_purchase(self.mem, product_id, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result({
      product_id,
      purchase_token: "",
      order_id: None,
      acknowledged: false,
      state: @caps_iap.IapPurchaseState::Failed(
        "Google Play Billing requires Android JNI runtime",
      ),
    })
    return
  }
  let act = match self.activity {
    Some(a) => a
    None => {
      on_result({
        product_id,
        purchase_token: "",
        order_id: None,
        acknowledged: false,
        state: @caps_iap.IapPurchaseState::Failed("no Android Activity"),
      })
      return
    }
  }
  let details = match self.cached_details.get(product_id) {
    Some(d) => d
    None => {
      on_result({
        product_id,
        purchase_token: "",
        order_id: None,
        acknowledged: false,
        state: @caps_iap.IapPurchaseState::Failed(
          "product not queried yet: \{product_id}",
        ),
      })
      return
    }
  }
  self.ensure_client(fn(client_opt) {
    match client_opt {
      None =>
        on_result({
          product_id,
          purchase_token: "",
          order_id: None,
          acknowledged: false,
          state: @caps_iap.IapPurchaseState::Failed(
            "Google Play BillingClient unavailable",
          ),
        })
      Some(client) => {
        self.pending_purchase_cb = Some(on_result)
        let pdp = @ComAndroidBillingclientApi.BillingFlowParams_ProductDetailsParams::new_builder()
          .set_product_details(details)
          .build()
        let list : @JavaUtil.ArrayList[
          @ComAndroidBillingclientApi.BillingFlowParams_ProductDetailsParams,
        ] = @JavaUtil.ArrayList::new()
        ignore(list.add(pdp))
        let flow_params = @ComAndroidBillingclientApi.BillingFlowParams::new_builder()
          .set_product_details_params_list(list)
          .build()
        let res = client.launch_billing_flow(act, flow_params)
        if res.get_response_code() !=
          @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK {
          self.pending_purchase_cb = None
          on_result({
            product_id,
            purchase_token: "",
            order_id: None,
            acknowledged: false,
            state: @caps_iap.IapPurchaseState::Failed(res.get_debug_message()),
          })
        }
      }
    }
  })
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn acknowledge_purchase(
  self,
  purchase_token,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::acknowledge_purchase(
      self.mem,
      purchase_token,
      on_result,
    )
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Google Play Billing requires Android JNI runtime"))
    return
  }
  self.ensure_client(fn(client_opt) {
    match client_opt {
      None => on_result(Err("Google Play BillingClient unavailable"))
      Some(client) => {
        let params = @ComAndroidBillingclientApi.AcknowledgePurchaseParams::new_builder()
          .set_purchase_token(purchase_token)
          .build()
        let listener = @ComAndroidBillingclientApi.AcknowledgePurchaseResponseListener::implement(fn(
            res,
          ) {
            if res.get_response_code() ==
              @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK {
              on_result(Ok(()))
            } else {
              on_result(Err(res.get_debug_message()))
            }
          },
        ) catch {
          err => {
            on_result(Err("Acknowledge listener failed: \{err}"))
            return
          }
        }
        client.acknowledge_purchase(params, listener)
      }
    }
  })
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn restore_purchases(
  self,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::restore_purchases(self.mem, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Google Play Billing requires Android JNI runtime"))
    return
  }
  self.ensure_client(fn(client_opt) {
    match client_opt {
      None => on_result(Err("Google Play BillingClient unavailable"))
      Some(client) => {
        let params = @ComAndroidBillingclientApi.QueryPurchasesParams::new_builder()
          .set_product_type(
            @ComAndroidBillingclientApi.BillingClient_ProductType_INAPP,
          )
          .build()
        let proxy = @JniRuntime.implement(
          [b"com/android/billingclient/api/PurchasesResponseListener"],
          fn(name, args) {
            if name == "onQueryPurchasesResponse" && args.length() >= 2 {
              let code = match args[0] {
                Some(obj) =>
                  @ComAndroidBillingclientApi.BillingResult::from_jobject(obj).get_response_code()
                None => -1
              }
              if code !=
                @ComAndroidBillingclientApi.BillingClient_BillingResponseCode_OK {
                on_result(Err("queryPurchases failed: code \{code}"))
              } else {
                let out : Array[@caps_iap.IapPurchase] = []
                match args[1] {
                  Some(list_obj) => {
                    let list : @JavaUtil.List[
                      @ComAndroidBillingclientApi.Purchase,
                    ] = @JavaUtil.List::from_jobject(list_obj)
                    let n = list.size()
                    for i = 0; i < n; i = i + 1 {
                      match list.get(i) {
                        Some(p) => out.push(parse_billing_purchase(p))
                        None => ()
                      }
                    }
                  }
                  None => ()
                }
                on_result(Ok(out))
              }
            }
            None
          },
        ) catch {
          err => {
            on_result(Err("PurchasesResponseListener proxy failed: \{err}"))
            return
          }
        }
        client.query_purchases_async(
          params,
          @ComAndroidBillingclientApi.PurchasesResponseListener::from_jobject(
            proxy,
          ),
        )
      }
    }
  })
}

///|
/// Android Push Notification & Channel driver backed by Android `NotificationManager`
/// / `NotificationChannel` (API 26+) plus FCM/OEM shell token & message hooks.
