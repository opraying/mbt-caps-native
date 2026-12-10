///|
/// Platform implementation of `opraying/caps/Iap` (IosIapDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// iOS StoreKit In-App Purchase driver implementing `@caps_iap.IapDriver`.
pub struct IosIapDriver {
  headless : Bool
  fallback : @caps_iap.MemoryIapDriver
  products_cache : Map[String, @StoreKit.SKProduct]
  active_requests : Array[@StoreKit.SKProductsRequest]
  active_delegates : Array[@StoreKit.SKProductsRequestDelegate]
  pending_transactions : Map[String, @StoreKit.SKPaymentTransaction]
  purchase_callbacks : Map[String, (@caps_iap.IapPurchase) -> Unit]
  restore_callbacks : Array[
    (Result[Array[@caps_iap.IapPurchase], String]) -> Unit,
  ]
  restored_buffer : Array[@caps_iap.IapPurchase]
  mut observer : @StoreKit.SKPaymentTransactionObserver?
}

///|
pub fn IosIapDriver::new(headless~ : Bool = false) -> IosIapDriver {
  {
    headless,
    fallback: @caps_iap.MemoryIapDriver::new(),
    products_cache: Map([]),
    active_requests: [],
    active_delegates: [],
    pending_transactions: Map([]),
    purchase_callbacks: Map([]),
    restore_callbacks: [],
    restored_buffer: [],
    observer: None,
  }
}

///|
fn IosIapDriver::is_native_active(self : IosIapDriver) -> Bool {
  !self.headless && @UIKit.is_uikit_available()
}

///|
pub fn IosIapDriver::register_fallback_product(
  self : IosIapDriver,
  product : @caps_iap.IapProduct,
) -> Unit {
  self.fallback.register_product(product)
}

///|
pub fn IosIapDriver::set_fallback_wallet_pay_networks(
  self : IosIapDriver,
  networks : Array[@caps_iap.WalletNetwork],
) -> Unit {
  self.fallback.set_wallet_pay_networks(networks)
}

///|
pub fn IosIapDriver::set_fallback_wallet_pay_next_result(
  self : IosIapDriver,
  result : @caps_iap.WalletPayResult?,
) -> Unit {
  self.fallback.set_wallet_pay_next_result(result)
}

///|
/// Prompt the native iOS App Store review dialog via `SKStoreReviewController`.
pub fn IosIapDriver::request_review(self : IosIapDriver) -> Bool {
  if !self.is_native_active() {
    return false
  }
  @StoreKit.SKStoreReviewController::request_review()
  true
}

///|

///|
let ios_sk_class_seq : Ref[Int32] = { val: 0, }

///|
fn ios_next_sk_class_name(prefix : String) -> String {
  ios_sk_class_seq.val += 1
  "\{prefix}_\{ios_sk_class_seq.val}"
}

///|
fn IosIapDriver::ensure_observer(self : IosIapDriver) -> Unit {
  if !self.is_native_active() || !(self.observer is None) {
    return
  }
  let decl = @Objc2Runtime.ClassDecl::new(
    ios_next_sk_class_name("CapsIosSKObserver"),
  ).conform("SKPaymentTransactionObserver")
  let decl = @StoreKit.SKPaymentTransactionObserver::on_updated_transactions(
    decl,
    fn(_self, queue, txns) {
      for obj in txns.iter() {
        match @StoreKit.SKPaymentTransaction::cast(obj) {
          Some(txn) => {
            let product_id = txn.payment().product_identifier()
            let token = txn.transaction_identifier().unwrap_or(product_id)
            let st = txn.transaction_state()
            if st == @StoreKit.SKPaymentTransactionState::purchased() {
              self.pending_transactions.set(token, txn)
              let purchase : @caps_iap.IapPurchase = {
                product_id,
                purchase_token: token,
                order_id: txn.transaction_identifier(),
                acknowledged: false,
                state: @caps_iap.IapPurchaseState::Purchased,
              }
              match self.purchase_callbacks.get(product_id) {
                Some(cb) => {
                  ignore(self.purchase_callbacks.remove(product_id))
                  cb(purchase)
                }
                None => ()
              }
            } else if st == @StoreKit.SKPaymentTransactionState::restored() {
              self.pending_transactions.set(token, txn)
              self.restored_buffer.push({
                product_id,
                purchase_token: token,
                order_id: txn.transaction_identifier(),
                acknowledged: false,
                state: @caps_iap.IapPurchaseState::Purchased,
              })
            } else if st == @StoreKit.SKPaymentTransactionState::deferred() {
              match self.purchase_callbacks.get(product_id) {
                Some(cb) =>
                  cb({
                    product_id,
                    purchase_token: token,
                    order_id: txn.transaction_identifier(),
                    acknowledged: false,
                    state: @caps_iap.IapPurchaseState::Pending,
                  })
                None => ()
              }
            } else if st == @StoreKit.SKPaymentTransactionState::failed() {
              let state = match txn.error() {
                Some(err) =>
                  if err.code() == 2L {
                    @caps_iap.IapPurchaseState::Cancelled
                  } else {
                    @caps_iap.IapPurchaseState::Failed(
                      err.localized_description(),
                    )
                  }
                None => @caps_iap.IapPurchaseState::Failed("purchase failed")
              }
              queue.finish_transaction(txn)
              match self.purchase_callbacks.get(product_id) {
                Some(cb) => {
                  ignore(self.purchase_callbacks.remove(product_id))
                  cb({
                    product_id,
                    purchase_token: "",
                    order_id: None,
                    acknowledged: false,
                    state,
                  })
                }
                None => ()
              }
            }
          }
          None => ()
        }
      }
    },
  )
  let decl = @StoreKit.SKPaymentTransactionObserver::on_payment_queue_restore_completed_transactions_finished(
    decl,
    fn(_self, _queue) {
      let restored = self.restored_buffer.copy()
      self.restored_buffer.clear()
      let cbs = self.restore_callbacks.copy()
      self.restore_callbacks.clear()
      for cb in cbs {
        cb(Ok(restored.copy()))
      }
    },
  )
  let decl = @StoreKit.SKPaymentTransactionObserver::on_restore_completed_transactions_failed_with_error(
    decl,
    fn(_self, _queue, err) {
      let msg = err.localized_description()
      let cbs = self.restore_callbacks.copy()
      self.restore_callbacks.clear()
      for cb in cbs {
        cb(Err(msg))
      }
    },
  )
  match decl.instance() {
    Some(obj) => {
      let obs = @StoreKit.SKPaymentTransactionObserver::from_object(obj)
      self.observer = Some(obs)
      @StoreKit.SKPaymentQueue::default_queue().add_transaction_observer(obs)
    }
    None => ()
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn is_available(self) {
  if self.headless {
    @caps_iap.IapDriver::is_available(self.fallback)
  } else if self.is_native_active() {
    @StoreKit.SKPaymentQueue::can_make_payments()
  } else {
    false
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn query_products(
  self,
  ids,
  kind,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::query_products(self.fallback, ids, kind, on_result)
    return
  }
  if !self.is_native_active() {
    on_result(Err("iOS StoreKit requires UIKit runtime"))
    return
  }
  if ids.length() == 0 {
    on_result(Ok([]))
    return
  }
  let ns_ids : Array[@Foundation.NSString] = ids.map(fn(id) {
    @Foundation.NSString::of(id)
  })
  let id_set = @Foundation.NSSetOf::from_array(ns_ids[:])
  let req = @StoreKit.SKProductsRequest::new_with_product_identifiers(id_set)
  let decl = @Objc2Runtime.ClassDecl::new(
    ios_next_sk_class_name("CapsIosSKProductsDelegate"),
  ).conform("SKProductsRequestDelegate")
  let decl = @StoreKit.SKProductsRequestDelegate::on_did_receive_response(
    decl,
    fn(_self, _req, resp) {
      let out : Array[@caps_iap.IapProduct] = []
      for prod in resp.products().to_array() {
        let pid = prod.product_identifier()
        self.products_cache.set(pid, prod)
        let price_val = prod.price().double_value()
        let price_micros = (price_val * 1000000.0).to_int64()
        let currency = prod.price_locale().currency_code().unwrap_or("USD")
        out.push({
          id: pid,
          title: prod.localized_title(),
          description: prod.localized_description(),
          formatted_price: "\{currency} \{price_val}",
          price_micros,
          currency_code: currency,
          kind,
        })
      }
      on_result(Ok(out))
    },
  )
  let decl = @StoreKit.SKRequestDelegate::on_did_fail_with_error(decl, fn(
    _self,
    _req,
    err,
  ) {
    on_result(Err(err.localized_description()))
  })
  match decl.instance() {
    Some(obj) => {
      let delegate = @StoreKit.SKProductsRequestDelegate::from_object(obj)
      self.active_requests.push(req)
      self.active_delegates.push(delegate)
      req.set_delegate(Some(delegate))
      req.as_skrequest().start()
    }
    None => on_result(Err("failed to instantiate SKProductsRequestDelegate"))
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn launch_purchase(
  self,
  product_id,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::launch_purchase(self.fallback, product_id, on_result)
    return
  }
  if !self.is_native_active() {
    on_result({
      product_id,
      purchase_token: "",
      order_id: None,
      acknowledged: false,
      state: @caps_iap.IapPurchaseState::Failed(
        "iOS StoreKit requires UIKit runtime",
      ),
    })
    return
  }
  self.ensure_observer()
  match self.products_cache.get(product_id) {
    Some(prod) => {
      self.purchase_callbacks.set(product_id, on_result)
      let payment = @StoreKit.SKPayment::payment_with_product(prod)
      @StoreKit.SKPaymentQueue::default_queue().add_payment(payment)
    }
    None =>
      on_result({
        product_id,
        purchase_token: "",
        order_id: None,
        acknowledged: false,
        state: @caps_iap.IapPurchaseState::Failed(
          "product not loaded in StoreKit cache: \{product_id}",
        ),
      })
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn acknowledge_purchase(
  self,
  purchase_token,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::acknowledge_purchase(
      self.fallback,
      purchase_token,
      on_result,
    )
    return
  }
  if !self.is_native_active() {
    on_result(Err("iOS StoreKit requires UIKit runtime"))
    return
  }
  match self.pending_transactions.get(purchase_token) {
    Some(txn) => {
      @StoreKit.SKPaymentQueue::default_queue().finish_transaction(txn)
      ignore(self.pending_transactions.remove(purchase_token))
      on_result(Ok(()))
    }
    None => on_result(Err("unknown StoreKit transaction: \{purchase_token}"))
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn restore_purchases(
  self,
  on_result,
) {
  if self.headless {
    @caps_iap.IapDriver::restore_purchases(self.fallback, on_result)
    return
  }
  if !self.is_native_active() {
    on_result(Err("iOS StoreKit requires UIKit runtime"))
    return
  }
  self.ensure_observer()
  self.restore_callbacks.push(on_result)
  @StoreKit.SKPaymentQueue::default_queue().restore_completed_transactions()
}

///|
fn ios_wallet_network_nsstring(
  network : @caps_iap.WalletNetwork,
) -> @Foundation.NSString {
  let raw = match network {
    @caps_iap.WalletNetwork::Visa =>
      @PassKit.pk_payment_network_visa().unwrap_or("Visa")
    @caps_iap.WalletNetwork::MasterCard =>
      @PassKit.pk_payment_network_master_card().unwrap_or("MasterCard")
    @caps_iap.WalletNetwork::Amex =>
      @PassKit.pk_payment_network_amex().unwrap_or("Amex")
    @caps_iap.WalletNetwork::Discover =>
      @PassKit.pk_payment_network_discover().unwrap_or("Discover")
    @caps_iap.WalletNetwork::UnionPay =>
      @PassKit.pk_payment_network_china_union_pay().unwrap_or("ChinaUnionPay")
    @caps_iap.WalletNetwork::Jcb =>
      @PassKit.pk_payment_network_jcb().unwrap_or("JCB")
    @caps_iap.WalletNetwork::Custom(name) => name
  }
  @Foundation.NSString::of(raw)
}

///|
fn ios_minor_amount_to_decimal_string(amount_minor : Int64) -> String {
  let neg = amount_minor < 0L
  let abs_val = if neg { -amount_minor } else { amount_minor }
  let major = abs_val / 100L
  let frac = abs_val % 100L
  let frac_str = if frac < 10L { "0\{frac}" } else { "\{frac}" }
  if neg {
    "-\{major}.\{frac_str}"
  } else {
    "\{major}.\{frac_str}"
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn can_use_wallet_pay(
  self,
  networks,
) {
  if self.headless {
    return @caps_iap.IapDriver::can_use_wallet_pay(self.fallback, networks)
  }
  if !self.is_native_active() {
    return false
  }
  if @PassKit.PKPaymentAuthorizationController::static_class() is None {
    return false
  }
  if networks.is_empty() {
    @PassKit.PKPaymentAuthorizationController::can_make_payments()
  } else {
    let ns_nets = networks.map(ios_wallet_network_nsstring)
    @PassKit.PKPaymentAuthorizationController::can_make_payments_using_networks(
      @Foundation.NSArrayOf::from_array(ns_nets[:]),
    )
  }
}

///|
pub impl @caps_iap.IapDriver for IosIapDriver with fn present_wallet_pay(
  self,
  req,
) {
  if self.headless {
    return @caps_iap.IapDriver::present_wallet_pay(self.fallback, req)
  }
  if !self.is_native_active() {
    return @caps_iap.WalletPayResult::Unavailable(
      "iOS Apple Pay requires UIKit runtime",
    )
  }
  if req.merchant_id.trim().to_owned() == "" {
    return @caps_iap.WalletPayResult::Failed("merchant_id must not be empty")
  }
  if req.country_code.trim().to_owned() == "" ||
    req.currency_code.trim().to_owned() == "" {
    return @caps_iap.WalletPayResult::Failed(
      "country_code and currency_code must not be empty",
    )
  }
  if req.line_items.is_empty() {
    return @caps_iap.WalletPayResult::Failed("line_items must not be empty")
  }
  if @PassKit.PKPaymentAuthorizationController::static_class() is None {
    return @caps_iap.WalletPayResult::Unavailable(
      "PassKit framework unavailable",
    )
  }
  let ns_nets = req.supported_networks.map(ios_wallet_network_nsstring)
  let can_pay = if ns_nets.is_empty() {
    @PassKit.PKPaymentAuthorizationController::can_make_payments()
  } else {
    @PassKit.PKPaymentAuthorizationController::can_make_payments_using_networks(
      @Foundation.NSArrayOf::from_array(ns_nets[:]),
    )
  }
  if !can_pay {
    return @caps_iap.WalletPayResult::Unavailable(
      "Apple Pay is unavailable or has no enrolled cards for requested networks",
    )
  }
  let pk_req = @PassKit.PKPaymentRequest::new()
  pk_req.set_merchant_identifier(@Foundation.NSString::of(req.merchant_id))
  pk_req.set_country_code(@Foundation.NSString::of(req.country_code))
  pk_req.set_currency_code(@Foundation.NSString::of(req.currency_code))
  pk_req.set_merchant_capabilities(
    @PassKit.PKMerchantCapability::capability3_ds(),
  )
  if ns_nets.is_empty() {
    pk_req.set_supported_networks(
      @PassKit.PKPaymentRequest::available_networks(),
    )
  } else {
    pk_req.set_supported_networks(@Foundation.NSArrayOf::from_array(ns_nets[:]))
  }
  let summary_items : Array[@PassKit.PKPaymentSummaryItem] = []
  for item in req.line_items {
    let dec = @Foundation.NSDecimalNumber::decimal_number_with_string(
      number_value=@Foundation.NSString::of(
        ios_minor_amount_to_decimal_string(item.amount_minor),
      ),
    )
    let item_type = if item.is_pending {
      @PassKit.PKPaymentSummaryItemTypePending
    } else {
      @PassKit.PKPaymentSummaryItemTypeFinal
    }
    summary_items.push(
      @PassKit.PKPaymentSummaryItem::summary_item_with_label_amount_type(
        @Foundation.NSString::of(item.label),
        dec,
        item_type,
      ),
    )
  }
  pk_req.set_payment_summary_items(
    @Foundation.NSArrayOf::from_array(summary_items[:]),
  )
  if req.required_billing_contact {
    match @PassKit.pk_contact_field_postal_address() {
      Some(field) =>
        pk_req.set_required_billing_contact_fields(
          @Foundation.NSSetOf::from_array([@Foundation.NSString::of(field)]),
        )
      None => ()
    }
  }
  if req.required_shipping_contact {
    match @PassKit.pk_contact_field_postal_address() {
      Some(field) =>
        pk_req.set_required_shipping_contact_fields(
          @Foundation.NSSetOf::from_array([@Foundation.NSString::of(field)]),
        )
      None => ()
    }
  }
  if @Foundation.NSBundle::main_bundle().bundle_identifier() is None {
    return @caps_iap.WalletPayResult::Unavailable(
      "Apple Pay presentation requires a signed app bundle with merchant entitlements",
    )
  }
  let done : Ref[Bool] = { val: false, }
  let present_failed : Ref[Bool] = { val: false, }
  let authorized : Ref[@caps_iap.WalletPayResult?] = { val: None, }
  let decl = @Objc2Runtime.ClassDecl::new(
    ios_next_sk_class_name("CapsIosPKDelegate"),
  ).conform("PKPaymentAuthorizationControllerDelegate")
  let decl = @PassKit.PKPaymentAuthorizationControllerDelegate::on_did_authorize_payment(
    decl,
    fn(_self, _ctrl, payment, completion) {
      let token = payment.token()
      let tx_id = token.transaction_identifier()
      let net = token.payment_method().network().unwrap_or("unknown")
      let data = token.payment_data()
      let raw_bytes = data.to_bytes()
      let token_json = try @utf8.decode(raw_bytes) catch {
        _ => {
          let b64 = data.base64_encoded_string_with_options(
            @Objc2Runtime.Bitflags::empty(),
          )
          "{\"dataBase64\":\"\{b64}\"}"
        }
      } noraise {
        s => if s.length() > 0 { s } else { "{\"dataBase64\":\"\"}" }
      }
      authorized.val = Some(
        @caps_iap.WalletPayResult::Authorized(
          token_json~,
          network=net,
          transaction_id=tx_id,
        ),
      )
      completion(
        @Objc2Runtime.enum_from_i64(
          @PassKit.PKPaymentAuthorizationStatusSuccess,
        ),
      )
    },
  )
  let decl = @PassKit.PKPaymentAuthorizationControllerDelegate::on_payment_authorization_controller_did_finish(
    decl,
    fn(_self, ctrl) {
      ctrl.dismiss(fn() { () })
      done.val = true
    },
  )
  let delegate = match decl.instance() {
    Some(obj) =>
      @PassKit.PKPaymentAuthorizationControllerDelegate::from_object(obj)
    None =>
      return @caps_iap.WalletPayResult::Failed(
        "failed to instantiate PKPaymentAuthorizationControllerDelegate",
      )
  }
  let ctrl = @PassKit.PKPaymentAuthorizationController::alloc().init_with_payment_request(
    pk_req,
  )
  ctrl.set_delegate(Some(delegate))
  ctrl.present(fn(ok) {
    if !ok {
      present_failed.val = true
      done.val = true
    }
  })
  let mut ticks = 0
  while !done.val && ticks < 3000 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.02),
    )
    ticks += 1
  }
  ignore(delegate)
  match authorized.val {
    Some(res) => res
    None =>
      if present_failed.val {
        @caps_iap.WalletPayResult::Unavailable(
          "Apple Pay sheet could not be presented (check simulator, entitlements, or merchant_id)",
        )
      } else if !done.val {
        @caps_iap.WalletPayResult::Failed("Apple Pay authorization timed out")
      } else {
        @caps_iap.WalletPayResult::Cancelled
      }
  }
}

///|
/// iOS UserNotifications + APNs Push driver implementing `@caps_push.PushDriver`.
