///|
/// Shared Apple-family implementation of `opraying/caps/Bluetooth` over
/// `CoreBluetooth` (`CBCentralManager`, `CBPeripheral`, `CBPeripheralDelegate`
/// GATT discovery/read/write/notify, and `CBPeripheralManager`).

///|
fn apple_ble_norm_uuid(s : String) -> String {
  s.trim().to_owned().to_upper()
}

///|
fn apple_ble_char_key(
  periph_id : String,
  service_uuid : String,
  char_uuid : String,
) -> String {
  "\{periph_id}|\{apple_ble_norm_uuid(service_uuid)}|\{apple_ble_norm_uuid(char_uuid)}"
}

///|
priv enum PendingBleGattOp {
  Read((Result[Bytes, String]) -> Unit)
  Write(Bytes, @caps_bluetooth.BleWriteMode, (Result[Unit, String]) -> Unit)
  Subscribe((Bytes) -> Unit)
}

///|
pub struct AppleBleDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_bluetooth.BleDriver
  mut central : @CoreBluetooth.CBCentralManager?
  mut central_delegate : @CoreBluetooth.CBCentralManagerDelegate?
  mut peripheral_delegate : @CoreBluetooth.CBPeripheralDelegate?
  mut peripheral_mgr : @CoreBluetooth.CBPeripheralManager?
  mut scan_cb : ((@caps_bluetooth.BlePeripheral) -> Unit)?
  discovered : Map[String, @CoreBluetooth.CBPeripheral]
  connected : Map[String, Bool]
  connect_cbs : Map[String, (Result[Unit, String]) -> Unit]
  chars : Map[String, @CoreBluetooth.CBCharacteristic]
  read_cbs : Map[String, Array[(Result[Bytes, String]) -> Unit]]
  write_cbs : Map[String, Array[(Result[Unit, String]) -> Unit]]
  notify_cbs : Map[String, (Bytes) -> Unit]
  priv pending_ops : Map[String, Array[PendingBleGattOp]]
}

///|
pub fn AppleBleDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleBleDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_bluetooth.MemoryBleDriver::new(),
    central: None,
    central_delegate: None,
    peripheral_delegate: None,
    peripheral_mgr: None,
    scan_cb: None,
    discovered: Map([]),
    connected: Map([]),
    connect_cbs: Map([]),
    chars: Map([]),
    read_cbs: Map([]),
    write_cbs: Map([]),
    notify_cbs: Map([]),
    pending_ops: Map([]),
  }
}

///|
fn AppleBleDriver::is_native_active(self : AppleBleDriver) -> Bool {
  !self.headless &&
  self.runtime_available &&
  @CoreBluetooth.CBCentralManager::static_class() is Some(_)
}

///|
fn AppleBleDriver::ensure_peripheral_delegate(
  self : AppleBleDriver,
) -> @CoreBluetooth.CBPeripheralDelegate? {
  match self.peripheral_delegate {
    Some(d) => Some(d)
    None => {
      let decl = @Objc2Runtime.ClassDecl::new(
        apple_next_class_name("CapsAppleBlePeripheralDelegate"),
      ).conform("CBPeripheralDelegate")
      let decl = @CoreBluetooth.CBPeripheralDelegate::on_did_discover_services(
        decl,
        fn(_self, peripheral, err_opt) {
          if err_opt is Some(_) {
            return
          }
          match peripheral.services() {
            Some(svcs) =>
              for svc in svcs.iter() {
                peripheral.discover_characteristics(None, for_service=svc)
              }
            None => ()
          }
        },
      )
      let decl = @CoreBluetooth.CBPeripheralDelegate::on_did_discover_characteristics_for_service(
        decl,
        fn(_self, peripheral, service, err_opt) {
          if err_opt is Some(_) {
            return
          }
          let pid = peripheral.as_cbpeer().identifier().uuid_string()
          let suuid = service.as_cbattribute().uuid().uuid_string()
          match service.characteristics() {
            Some(chs) =>
              for ch in chs.iter() {
                let cuuid = ch.as_cbattribute().uuid().uuid_string()
                let key = apple_ble_char_key(pid, suuid, cuuid)
                self.chars.set(key, ch)
                match self.pending_ops.get(key) {
                  Some(ops) => {
                    self.pending_ops.remove(key)
                    for op in ops {
                      match op {
                        Read(cb) => self.dispatch_read(peripheral, key, ch, cb)
                        Write(data, mode, cb) =>
                          self.dispatch_write(
                            peripheral, key, ch, data, mode, cb,
                          )
                        Subscribe(cb) => {
                          self.notify_cbs.set(key, cb)
                          peripheral.set_notify_value(
                            true,
                            for_characteristic=ch,
                          )
                        }
                      }
                    }
                  }
                  None => ()
                }
              }
            None => ()
          }
        },
      )
      let decl = @CoreBluetooth.CBPeripheralDelegate::on_did_update_value_for_characteristic(
        decl,
        fn(_self, peripheral, ch, err_opt) {
          let pid = peripheral.as_cbpeer().identifier().uuid_string()
          let suuid = match ch.service() {
            Some(svc) => svc.as_cbattribute().uuid().uuid_string()
            None => ""
          }
          let cuuid = ch.as_cbattribute().uuid().uuid_string()
          let key = apple_ble_char_key(pid, suuid, cuuid)
          let bytes = match ch.value() {
            Some(d) => d.to_bytes()
            None => b""
          }
          match self.read_cbs.get(key) {
            Some(cbs) => {
              self.read_cbs.remove(key)
              let res : Result[Bytes, String] = match err_opt {
                Some(e) => Err(e.localized_description())
                None => Ok(bytes)
              }
              for cb in cbs {
                cb(res)
              }
            }
            None => ()
          }
          if err_opt is None {
            match self.notify_cbs.get(key) {
              Some(cb) => cb(bytes)
              None => ()
            }
          }
        },
      )
      let decl = @CoreBluetooth.CBPeripheralDelegate::on_did_write_value_for_characteristic(
        decl,
        fn(_self, peripheral, ch, err_opt) {
          let pid = peripheral.as_cbpeer().identifier().uuid_string()
          let suuid = match ch.service() {
            Some(svc) => svc.as_cbattribute().uuid().uuid_string()
            None => ""
          }
          let cuuid = ch.as_cbattribute().uuid().uuid_string()
          let key = apple_ble_char_key(pid, suuid, cuuid)
          match self.write_cbs.get(key) {
            Some(cbs) => {
              self.write_cbs.remove(key)
              let res : Result[Unit, String] = match err_opt {
                Some(e) => Err(e.localized_description())
                None => Ok(())
              }
              for cb in cbs {
                cb(res)
              }
            }
            None => ()
          }
        },
      )
      match decl.instance() {
        Some(obj) => {
          let del = @CoreBluetooth.CBPeripheralDelegate::from_object(obj)
          self.peripheral_delegate = Some(del)
          Some(del)
        }
        None => None
      }
    }
  }
}

///|
fn AppleBleDriver::dispatch_read(
  self : AppleBleDriver,
  peripheral : @CoreBluetooth.CBPeripheral,
  key : String,
  ch : @CoreBluetooth.CBCharacteristic,
  cb : (Result[Bytes, String]) -> Unit,
) -> Unit {
  let list = match self.read_cbs.get(key) {
    Some(l) => l
    None => {
      let l : Array[(Result[Bytes, String]) -> Unit] = []
      self.read_cbs.set(key, l)
      l
    }
  }
  list.push(cb)
  peripheral.read_value_for_characteristic(ch)
}

///|
fn AppleBleDriver::dispatch_write(
  self : AppleBleDriver,
  peripheral : @CoreBluetooth.CBPeripheral,
  key : String,
  ch : @CoreBluetooth.CBCharacteristic,
  data : Bytes,
  mode : @caps_bluetooth.BleWriteMode,
  cb : (Result[Unit, String]) -> Unit,
) -> Unit {
  let nsdata = @Foundation.NSData::from_bytes(data)
  match mode {
    WithResponse => {
      let list = match self.write_cbs.get(key) {
        Some(l) => l
        None => {
          let l : Array[(Result[Unit, String]) -> Unit] = []
          self.write_cbs.set(key, l)
          l
        }
      }
      list.push(cb)
      peripheral.write_value_for_characteristic(
        nsdata,
        ch,
        type_=@CoreBluetooth.CBCharacteristicWriteType::with_response(),
      )
    }
    WithoutResponse => {
      peripheral.write_value_for_characteristic(
        nsdata,
        ch,
        type_=@CoreBluetooth.CBCharacteristicWriteType::without_response(),
      )
      cb(Ok(()))
    }
  }
}

///|
fn AppleBleDriver::ensure_central(
  self : AppleBleDriver,
) -> @CoreBluetooth.CBCentralManager? {
  if !self.is_native_active() {
    return None
  }
  match self.central {
    Some(c) => Some(c)
    None => {
      let decl = @Objc2Runtime.ClassDecl::new(
        apple_next_class_name("CapsAppleBleCentralDelegate"),
      ).conform("CBCentralManagerDelegate")
      let decl = @CoreBluetooth.CBCentralManagerDelegate::on_did_discover_peripheral(
        decl,
        fn(_self, _mgr, peripheral, _adv, rssi_num) {
          let id = peripheral.as_cbpeer().identifier().uuid_string()
          self.discovered.set(id, peripheral)
          match self.scan_cb {
            Some(cb) =>
              cb({
                id,
                name: peripheral.name().unwrap_or(""),
                rssi: rssi_num.double_value().to_int(),
                service_uuids: [],
                connectable: true,
              })
            None => ()
          }
        },
      )
      let decl = @CoreBluetooth.CBCentralManagerDelegate::on_did_connect_peripheral(
        decl,
        fn(_self, _mgr, peripheral) {
          let id = peripheral.as_cbpeer().identifier().uuid_string()
          self.connected.set(id, true)
          match self.ensure_peripheral_delegate() {
            Some(pdel) => peripheral.set_delegate(Some(pdel))
            None => ()
          }
          peripheral.discover_services()
          match self.connect_cbs.get(id) {
            Some(cb) => {
              self.connect_cbs.remove(id)
              cb(Ok(()))
            }
            None => ()
          }
        },
      )
      let decl = @CoreBluetooth.CBCentralManagerDelegate::on_did_fail_to_connect_peripheral(
        decl,
        fn(_self, _mgr, peripheral, err) {
          let id = peripheral.as_cbpeer().identifier().uuid_string()
          self.connected.remove(id)
          match self.connect_cbs.get(id) {
            Some(cb) => {
              self.connect_cbs.remove(id)
              let msg = match err {
                Some(e) => e.localized_description()
                None => "ble connection failed"
              }
              cb(Err(msg))
            }
            None => ()
          }
        },
      )
      let central = match decl.instance() {
        Some(obj) => {
          let del = @CoreBluetooth.CBCentralManagerDelegate::from_object(obj)
          self.central_delegate = Some(del)
          @CoreBluetooth.CBCentralManager::new_with_delegate_queue(
            delegate=del,
            queue=@Dispatch.DispatchQueue::main(),
          )
        }
        None => @CoreBluetooth.CBCentralManager::new_with_delegate_queue()
      }
      self.central = Some(central)
      Some(central)
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn is_powered_on(
  self,
) {
  if self.headless {
    return self.fallback.is_powered_on()
  }
  if !self.is_native_active() {
    return false
  }
  match self.ensure_central() {
    Some(c) =>
      c.as_cbmanager().state() == @CoreBluetooth.CBManagerState::powered_on()
    None => false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn start_scan(
  self,
  service_uuids,
  on_device,
) {
  if self.headless {
    return self.fallback.start_scan(service_uuids, on_device)
  }
  if !self.is_native_active() {
    return false
  }
  match self.ensure_central() {
    Some(c) => {
      if c.as_cbmanager().state() != @CoreBluetooth.CBManagerState::powered_on() {
        return false
      }
      self.scan_cb = Some(on_device)
      if service_uuids.is_empty() {
        c.scan_for_peripherals_with_services()
      } else {
        let uuids : Array[@CoreBluetooth.CBUUID] = []
        for s in service_uuids {
          uuids.push(@CoreBluetooth.CBUUID::uuid_with_string(s))
        }
        let arr = @Foundation.NSArrayOf::from_array(uuids[:])
        c.scan_for_peripherals_with_services(service_uuids=arr)
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn stop_scan(self) {
  if self.headless {
    self.fallback.stop_scan()
    return
  }
  if !self.is_native_active() {
    return
  }
  self.scan_cb = None
  match self.central {
    Some(c) => c.stop_scan()
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn connect(
  self,
  peripheral_id,
  on_result,
) {
  if self.headless {
    self.fallback.connect(peripheral_id, on_result)
    return
  }
  if !self.is_native_active() {
    on_result(Err("CoreBluetooth runtime unavailable"))
    return
  }
  match (self.ensure_central(), self.discovered.get(peripheral_id)) {
    (Some(c), Some(p)) => {
      self.connect_cbs.set(peripheral_id, on_result)
      c.connect_peripheral(p)
    }
    _ => on_result(Err("ble peripheral not discovered: \{peripheral_id}"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn disconnect(
  self,
  peripheral_id,
) {
  if self.headless {
    self.fallback.disconnect(peripheral_id)
    return
  }
  if !self.is_native_active() {
    return
  }
  self.connected.remove(peripheral_id)
  match (self.central, self.discovered.get(peripheral_id)) {
    (Some(c), Some(p)) => c.cancel_peripheral_connection(p)
    _ => ()
  }
}

///|
fn AppleBleDriver::enqueue_pending(
  self : AppleBleDriver,
  key : String,
  op : PendingBleGattOp,
) -> Unit {
  let list = match self.pending_ops.get(key) {
    Some(l) => l
    None => {
      let l : Array[PendingBleGattOp] = []
      self.pending_ops.set(key, l)
      l
    }
  }
  list.push(op)
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn read_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_result,
) {
  if self.headless {
    self.fallback.read_characteristic(
      peripheral_id, service_uuid, char_uuid, on_result,
    )
    return
  }
  if !self.is_native_active() {
    on_result(Err("CoreBluetooth runtime unavailable"))
    return
  }
  let peripheral = match self.discovered.get(peripheral_id) {
    Some(p) if self.connected.get(peripheral_id) == Some(true) => p
    _ => {
      on_result(Err("ble peripheral is not connected: \{peripheral_id}"))
      return
    }
  }
  let key = apple_ble_char_key(peripheral_id, service_uuid, char_uuid)
  match self.chars.get(key) {
    Some(ch) => self.dispatch_read(peripheral, key, ch, on_result)
    None => {
      self.enqueue_pending(key, Read(on_result))
      let su = @CoreBluetooth.CBUUID::uuid_with_string(service_uuid)
      peripheral.discover_services(
        service_uuids=@Foundation.NSArrayOf::from_array([su][:]),
      )
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn write_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  data,
  mode,
  on_result,
) {
  if self.headless {
    self.fallback.write_characteristic(
      peripheral_id, service_uuid, char_uuid, data, mode, on_result,
    )
    return
  }
  if !self.is_native_active() {
    on_result(Err("CoreBluetooth runtime unavailable"))
    return
  }
  let peripheral = match self.discovered.get(peripheral_id) {
    Some(p) if self.connected.get(peripheral_id) == Some(true) => p
    _ => {
      on_result(Err("ble peripheral is not connected: \{peripheral_id}"))
      return
    }
  }
  let key = apple_ble_char_key(peripheral_id, service_uuid, char_uuid)
  match self.chars.get(key) {
    Some(ch) => self.dispatch_write(peripheral, key, ch, data, mode, on_result)
    None => {
      self.enqueue_pending(key, Write(data, mode, on_result))
      let su = @CoreBluetooth.CBUUID::uuid_with_string(service_uuid)
      peripheral.discover_services(
        service_uuids=@Foundation.NSArrayOf::from_array([su][:]),
      )
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn subscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  cb,
) {
  if self.headless {
    return self.fallback.subscribe_characteristic(
      peripheral_id, service_uuid, char_uuid, cb,
    )
  }
  if !self.is_native_active() {
    return false
  }
  let peripheral = match self.discovered.get(peripheral_id) {
    Some(p) if self.connected.get(peripheral_id) == Some(true) => p
    _ => return false
  }
  let key = apple_ble_char_key(peripheral_id, service_uuid, char_uuid)
  match self.chars.get(key) {
    Some(ch) => {
      self.notify_cbs.set(key, cb)
      peripheral.set_notify_value(true, for_characteristic=ch)
      true
    }
    None => {
      self.enqueue_pending(key, Subscribe(cb))
      let su = @CoreBluetooth.CBUUID::uuid_with_string(service_uuid)
      peripheral.discover_services(
        service_uuids=@Foundation.NSArrayOf::from_array([su][:]),
      )
      true
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn unsubscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
) {
  if self.headless {
    self.fallback.unsubscribe_characteristic(
      peripheral_id, service_uuid, char_uuid,
    )
    return
  }
  if !self.is_native_active() {
    return
  }
  let key = apple_ble_char_key(peripheral_id, service_uuid, char_uuid)
  self.notify_cbs.remove(key)
  match (self.discovered.get(peripheral_id), self.chars.get(key)) {
    (Some(p), Some(ch)) => p.set_notify_value(false, for_characteristic=ch)
    _ => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn start_advertising(
  self,
  name,
  services,
) {
  if self.headless {
    return self.fallback.start_advertising(name, services)
  }
  if !self.is_native_active() {
    return false
  }
  let pm = match self.peripheral_mgr {
    Some(p) => p
    None => {
      let p = @CoreBluetooth.CBPeripheralManager::new_with_delegate_queue()
      self.peripheral_mgr = Some(p)
      p
    }
  }
  if pm.as_cbmanager().state() != @CoreBluetooth.CBManagerState::powered_on() {
    return false
  }
  ignore(name)
  ignore(services)
  pm.start_advertising()
  true
}

///|
pub impl @caps_bluetooth.BleDriver for AppleBleDriver with fn stop_advertising(
  self,
) {
  if self.headless {
    self.fallback.stop_advertising()
    return
  }
  if !self.is_native_active() {
    return
  }
  match self.peripheral_mgr {
    Some(p) => p.stop_advertising()
    None => ()
  }
}
