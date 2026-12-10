///|
/// Android BLE JNI descriptors, `ScanCallbackImpl`, `BluetoothGattCallbackImpl`,
/// and characteristic/CCCD helpers split from `bluetooth.mbt`.

///|
let m_android_ble_start_scan : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/le/BluetoothLeScanner", b"startScan", b"(Landroid/bluetooth/le/ScanCallback;)V",
  false,
)

///|
let m_android_ble_stop_scan : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/le/BluetoothLeScanner", b"stopScan", b"(Landroid/bluetooth/le/ScanCallback;)V",
  false,
)

///|
let m_android_ble_connect_gatt : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/BluetoothDevice", b"connectGatt", b"(Landroid/content/Context;ZLandroid/bluetooth/BluetoothGattCallback;)Landroid/bluetooth/BluetoothGatt;",
  false,
)

///|
let m_android_ble_device_name : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/BluetoothDevice", b"getName", b"()Ljava/lang/String;", false,
)

///|
let m_android_ble_start_adv : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/le/BluetoothLeAdvertiser", b"startAdvertising", b"(Landroid/bluetooth/le/AdvertiseSettings;Landroid/bluetooth/le/AdvertiseData;Landroid/bluetooth/le/AdvertiseCallback;)V",
  false,
)

///|
let m_android_ble_stop_adv : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/le/BluetoothLeAdvertiser", b"stopAdvertising", b"(Landroid/bluetooth/le/AdvertiseCallback;)V",
  false,
)

///|
let m_android_ble_adv_add_uuid : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/le/AdvertiseData$Builder", b"addServiceUuid", b"(Landroid/os/ParcelUuid;)Landroid/bluetooth/le/AdvertiseData$Builder;",
  false,
)

///|
let m_android_parcel_uuid_from_str : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/os/ParcelUuid", b"fromString", b"(Ljava/lang/String;)Landroid/os/ParcelUuid;",
  true,
)

///|
let m_android_ble_svc_uuid : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/BluetoothGattService", b"getUuid", b"()Ljava/util/UUID;", false,
)

///|
let m_android_ble_char_descriptor : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/bluetooth/BluetoothGattCharacteristic", b"getDescriptor", b"(Ljava/util/UUID;)Landroid/bluetooth/BluetoothGattDescriptor;",
  false,
)

///|
priv struct AndroidBleGattState {
  peripheral_id : String
  mut gatt : @AndroidBluetooth.BluetoothGatt?
  mut callback : @AndroidBluetooth.BluetoothGattCallback?
  mut pending_connect : ((Result[Unit, String]) -> Unit)?
  pending_reads : Map[String, (Result[Bytes, String]) -> Unit]
  pending_writes : Map[String, (Result[Unit, String]) -> Unit]
  subscriptions : Map[String, (Bytes) -> Unit]
}

///|
priv struct AndroidBleScanTarget {
  driver : AndroidBleDriver
  filter_uuids : Array[String]
  on_peripheral : (@caps_bluetooth.BlePeripheral) -> Unit
}

///|
impl @AndroidBluetoothLe.ScanCallbackImpl for AndroidBleScanTarget with fn on_scan_result(
  self,
  _host,
  _callback_type,
  result_opt,
) {
  let result = match result_opt {
    Some(r) => r
    None => return
  }
  let device = match result.device() {
    Some(d) => d
    None => return
  }
  let id = match device.address() {
    Some(addr) if addr != "" => addr
    _ => return
  }
  self.driver.discovered_devices.set(id, device)
  let mut name = match
    m_android_ble_device_name.invoke_string_0(device.as_jobject()) {
    Some(n) => n
    None => ""
  }
  let service_uuids : Array[String] = []
  match result.scan_record() {
    Some(rec) => {
      if name == "" {
        name = rec.device_name().unwrap_or("")
      }
      match rec.service_uuids() {
        Some(list) => {
          let list_obj = list.as_jobject()
          let n = m_android_list_size.invoke_i32_0(list_obj)
          for i = 0; i < n; i = i + 1 {
            let a = m_android_list_get.borrow_args(1)
            a.set_i32(0, i)
            let item = m_android_list_get.invoke_obj(list_obj, a)
            m_android_list_get.release_args()
            match item {
              Some(pu) =>
                match m_android_obj_to_string.invoke_string_0(pu) {
                  Some(u) if u != "" => service_uuids.push(u)
                  _ => ()
                }
              None => ()
            }
          }
        }
        None => ()
      }
    }
    None => ()
  }
  if self.filter_uuids.length() > 0 {
    let mut matched = false
    for want in self.filter_uuids {
      let want_lo = want.to_lower()
      for have in service_uuids {
        if have.to_lower() == want_lo {
          matched = true
          break
        }
      }
      if matched {
        break
      }
    }
    if !matched {
      return
    }
  }
  (self.on_peripheral)({
    id,
    name,
    rssi: result.rssi(),
    service_uuids,
    connectable: result.is_connectable(),
  })
}

///|
priv struct AndroidBleGattTarget {
  driver : AndroidBleDriver
  state : AndroidBleGattState
}

///|
fn android_ble_char_key(
  ch : @AndroidBluetooth.BluetoothGattCharacteristic,
) -> String {
  match ch.uuid() {
    Some(u) => u.to_string_().unwrap_or("").to_lower()
    None => ""
  }
}

///|
impl @AndroidBluetooth.BluetoothGattCallbackImpl for AndroidBleGattTarget with fn on_connection_state_change(
  self,
  _host,
  gatt_opt,
  status,
  new_state,
) {
  if status == 0 && new_state == 2 {
    match gatt_opt {
      Some(gatt) => {
        self.state.gatt = Some(gatt)
        if !gatt.discover_services() {
          match self.state.pending_connect {
            Some(cb) => {
              self.state.pending_connect = None
              cb(Err("BluetoothGatt.discoverServices() returned false"))
            }
            None => ()
          }
        }
      }
      None => ()
    }
  } else {
    match self.state.pending_connect {
      Some(cb) => {
        self.state.pending_connect = None
        cb(
          Err(
            "BLE connection failed or disconnected (status=\{status}, state=\{new_state})",
          ),
        )
      }
      None => ()
    }
    for _, cb in self.state.pending_reads {
      cb(Err("BLE peripheral disconnected before read completed"))
    }
    self.state.pending_reads.clear()
    for _, cb in self.state.pending_writes {
      cb(Err("BLE peripheral disconnected before write completed"))
    }
    self.state.pending_writes.clear()
    self.state.subscriptions.clear()
    self.driver.connections.remove(self.state.peripheral_id)
  }
}

///|
impl @AndroidBluetooth.BluetoothGattCallbackImpl for AndroidBleGattTarget with fn on_services_discovered(
  self,
  _host,
  _gatt_opt,
  status,
) {
  match self.state.pending_connect {
    Some(cb) => {
      self.state.pending_connect = None
      if status == 0 {
        cb(Ok(()))
      } else {
        cb(Err("BLE service discovery failed (status=\{status})"))
      }
    }
    None => ()
  }
}

///|
impl @AndroidBluetooth.BluetoothGattCallbackImpl for AndroidBleGattTarget with fn on_characteristic_read(
  self,
  _host,
  _gatt_opt,
  ch_opt,
  status,
) {
  let ch = match ch_opt {
    Some(c) => c
    None => return
  }
  let key = android_ble_char_key(ch)
  match self.state.pending_reads.get(key) {
    Some(cb) => {
      self.state.pending_reads.remove(key)
      if status == 0 {
        let data = match ch.value() {
          Some(arr) => arr.to_bytes()
          None => b""
        }
        cb(Ok(data))
      } else {
        cb(Err("BLE characteristic read failed (status=\{status})"))
      }
    }
    None => ()
  }
}

///|
impl @AndroidBluetooth.BluetoothGattCallbackImpl for AndroidBleGattTarget with fn on_characteristic_write(
  self,
  _host,
  _gatt_opt,
  ch_opt,
  status,
) {
  let ch = match ch_opt {
    Some(c) => c
    None => return
  }
  let key = android_ble_char_key(ch)
  match self.state.pending_writes.get(key) {
    Some(cb) => {
      self.state.pending_writes.remove(key)
      if status == 0 {
        cb(Ok(()))
      } else {
        cb(Err("BLE characteristic write failed (status=\{status})"))
      }
    }
    None => ()
  }
}

///|
impl @AndroidBluetooth.BluetoothGattCallbackImpl for AndroidBleGattTarget with fn on_characteristic_changed(
  self,
  _host,
  _gatt_opt,
  ch_opt,
) {
  let ch = match ch_opt {
    Some(c) => c
    None => return
  }
  let key = android_ble_char_key(ch)
  match self.state.subscriptions.get(key) {
    Some(cb) => {
      let data = match ch.value() {
        Some(arr) => arr.to_bytes()
        None => b""
      }
      cb(data)
    }
    None => ()
  }
}

///|
fn android_ble_find_characteristic(
  gatt : @AndroidBluetooth.BluetoothGatt,
  service_uuid : String,
  char_uuid : String,
) -> @AndroidBluetooth.BluetoothGattCharacteristic? {
  let want_svc = service_uuid.to_lower()
  let want_char = char_uuid.to_lower()
  let svcs = match gatt.services() {
    Some(l) => l
    None => return None
  }
  let svcs_obj = svcs.as_jobject()
  let svc_count = m_android_list_size.invoke_i32_0(svcs_obj)
  for i = 0; i < svc_count; i = i + 1 {
    let a = m_android_list_get.borrow_args(1)
    a.set_i32(0, i)
    let svc_item = m_android_list_get.invoke_obj(svcs_obj, a)
    m_android_list_get.release_args()
    match svc_item {
      Some(svc_obj) => {
        let svc_uuid_str = match m_android_ble_svc_uuid.invoke_obj_0(svc_obj) {
          Some(u_obj) =>
            m_android_obj_to_string
            .invoke_string_0(u_obj)
            .unwrap_or("")
            .to_lower()
          None => ""
        }
        if want_svc == "" || svc_uuid_str == want_svc {
          let svc = @AndroidBluetooth.BluetoothGattService::from_jobject(
            svc_obj,
          )
          match svc.characteristics() {
            Some(chars) => {
              let chars_obj = chars.as_jobject()
              let c_count = m_android_list_size.invoke_i32_0(chars_obj)
              for j = 0; j < c_count; j = j + 1 {
                let ca = m_android_list_get.borrow_args(1)
                ca.set_i32(0, j)
                let c_item = m_android_list_get.invoke_obj(chars_obj, ca)
                m_android_list_get.release_args()
                match c_item {
                  Some(c_obj) => {
                    let ch = @AndroidBluetooth.BluetoothGattCharacteristic::from_jobject(
                      c_obj,
                    )
                    if android_ble_char_key(ch) == want_char {
                      return Some(ch)
                    }
                  }
                  None => ()
                }
              }
            }
            None => ()
          }
        }
      }
      None => ()
    }
  }
  None
}

///|
fn android_ble_write_cccd(
  gatt : @AndroidBluetooth.BluetoothGatt,
  ch : @AndroidBluetooth.BluetoothGattCharacteristic,
  enable : Bool,
) -> Unit {
  let cccd_uuid = match
    @JavaUtil.UUID::from_string("00002902-0000-1000-8000-00805f9b34fb") {
    Some(u) => u
    None => return
  }
  let d_args = m_android_ble_char_descriptor.borrow_args(1)
  let held_u = cccd_uuid.as_jobject()
  d_args.set_obj(0, held_u)
  let desc_opt = m_android_ble_char_descriptor.invoke_obj(
    ch.as_jobject(),
    d_args,
  )
  m_android_ble_char_descriptor.release_args()
  @JniRuntime.keepalive(held_u)
  let desc = match desc_opt {
    Some(desc_obj) =>
      @AndroidBluetooth.BluetoothGattDescriptor::from_jobject(desc_obj)
    None => return
  }
  let val_opt = if enable {
    @AndroidBluetooth.BluetoothGattDescriptor::get_enable_notification_value()
  } else {
    @AndroidBluetooth.BluetoothGattDescriptor::get_disable_notification_value()
  }
  match val_opt {
    Some(v) =>
      if @AndroidBluetooth.BluetoothGatt::write_descriptor_array_byte_available() {
        ignore(gatt.write_descriptor_array_byte(desc, v) catch { _ => -1 })
      } else {
        ignore(desc.set_value(v))
        ignore(gatt.write_descriptor(desc))
      }
    None => ()
  }
}
