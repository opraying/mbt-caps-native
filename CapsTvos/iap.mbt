///|
/// Platform implementation of `opraying/caps/Iap` (TvOsIapDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsIapDriver {
  priv headless : Bool
  priv mem : @caps_iap.MemoryIapDriver?
  priv products_cache : Map[String, @StoreKit.SKProduct]
  priv active_requests : Array[@StoreKit.SKProductsRequest]
  priv active_delegates : Array[@StoreKit.SKProductsRequestDelegate]
  priv pending_transactions : Map[String, @StoreKit.SKPaymentTransaction]
  priv purchase_callbacks : Map[String, (@caps_iap.IapPurchase) -> Unit]
  priv restore_callbacks : Array[
    (Result[Array[@caps_iap.IapPurchase], String]) -> Unit,
  ]
  priv restored_buffer : Array[@caps_iap.IapPurchase]
  priv mut observer : @StoreKit.SKPaymentTransactionObserver?
}

///|
pub fn TvOsIapDriver::new(headless~ : Bool = false) -> TvOsIapDriver {
  let mem = if headless { Some(@caps_iap.MemoryIapDriver::new()) } else { None }
  {
    headless,
    mem,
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
/// tvOS does not provide `AppStore.showManageSubscriptions`.
pub fn TvOsIapDriver::manage_subscriptions(
  self : TvOsIapDriver,
) -> TvOsStoreSheetResult {
  ignore(self)
  TvOsStoreSheetResult::Unavailable(TVOS_IAP_SHEET_UNAVAILABLE_MSG)
}

///|
/// tvOS does not provide `Transaction.beginRefundRequest`.
pub fn TvOsIapDriver::request_refund(
  self : TvOsIapDriver,
  transaction_id : String,
) -> TvOsStoreSheetResult {
  ignore(self)
  ignore(transaction_id)
  TvOsStoreSheetResult::Unavailable(TVOS_IAP_SHEET_UNAVAILABLE_MSG)
}

///|
fn TvOsIapDriver::ensure_observer(self : TvOsIapDriver) -> Unit {
  if self.headless || !(self.observer is None) {
    return
  }
  let decl = @Objc2Runtime.ClassDecl::new(
    tvos_next_objc_class_name("HoltTvOsSKObserver"),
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
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn is_available(self) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::is_available(m)
    None => @StoreKit.SKPaymentQueue::can_make_payments()
  }
}

///|
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn query_products(
  self,
  ids,
  kind,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_iap.IapDriver::query_products(m, ids, kind, on_result)
      return
    }
    None => ()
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
    tvos_next_objc_class_name("HoltTvOsSKProductsDelegate"),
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
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn launch_purchase(
  self,
  product_id,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_iap.IapDriver::launch_purchase(m, product_id, on_result)
      return
    }
    None => ()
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
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn acknowledge_purchase(
  self,
  purchase_token,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_iap.IapDriver::acknowledge_purchase(m, purchase_token, on_result)
      return
    }
    None => ()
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
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn restore_purchases(
  self,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_iap.IapDriver::restore_purchases(m, on_result)
      return
    }
    None => ()
  }
  self.ensure_observer()
  self.restore_callbacks.push(on_result)
  @StoreKit.SKPaymentQueue::default_queue().restore_completed_transactions()
}

///|
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn can_use_wallet_pay(
  self,
  networks,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::can_use_wallet_pay(m, networks)
    None => false
  }
}

///|
pub impl @caps_iap.IapDriver for TvOsIapDriver with fn present_wallet_pay(
  self,
  req,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::present_wallet_pay(m, req)
    None =>
      @caps_iap.WalletPayResult::Unavailable(
        "tvOS does not support Apple Pay / PassKit",
      )
  }
}

// ============================================================================
// 4. TvOsPushDriver (Badge-only `UserNotifications`; alerts/banners unsupported)
// ============================================================================

///|
