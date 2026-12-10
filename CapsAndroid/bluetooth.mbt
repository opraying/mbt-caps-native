///|
/// Platform implementation of `opraying/caps/Bluetooth` (AndroidBleDriver).
/// Uses `android.bluetooth.le.BluetoothLeScanner`, `BluetoothDevice.connectGatt`,
/// `BluetoothGatt` / `BluetoothGattCallback`, and `BluetoothLeAdvertiser`.
/// Fails honestly off-Android or when the Bluetooth adapter is powered off.

///|
pub struct AndroidBleDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_bluetooth.MemoryBleDriver
  priv discovered_devices : Map[String, @AndroidBluetooth.BluetoothDevice]
  priv connections : Map[String, AndroidBleGattState]
  priv mut active_scan_cb : @AndroidBluetoothLe.ScanCallback?
  priv mut active_adv_cb : @AndroidBluetoothLe.AdvertiseCallback?
}

///|
pub fn AndroidBleDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidBleDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_bluetooth.MemoryBleDriver::new(powered_on=true),
    discovered_devices: Map([]),
    connections: Map([]),
    active_scan_cb: None,
    active_adv_cb: None,
  }
}

///|
pub fn AndroidBleDriver::add_peripheral(
  self : AndroidBleDriver,
  peripheral : @caps_bluetooth.BlePeripheral,
  services : Array[@caps_bluetooth.BleServiceSpec],
) -> Unit {
  self.mem.add_peripheral(peripheral, services)
}

///|
fn AndroidBleDriver::bluetooth_adapter(
  self : AndroidBleDriver,
) -> @AndroidBluetooth.BluetoothAdapter? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) =>
      match ctx.get_system_service(@AndroidContent.Context_BLUETOOTH_SERVICE) {
        Some(svc) =>
          @AndroidBluetooth.BluetoothManager::from_jobject(svc.as_jobject()).adapter()
        None => @AndroidBluetooth.BluetoothAdapter::default_adapter()
      }
    None => @AndroidBluetooth.BluetoothAdapter::default_adapter()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn is_powered_on(
  self,
) {
  if self.headless {
    return @caps_bluetooth.BleDriver::is_powered_on(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.bluetooth_adapter() {
    Some(adapter) => adapter.is_enabled()
    None => false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn start_scan(
  self,
  service_uuids,
  on_peripheral,
) {
  if self.headless {
    return @caps_bluetooth.BleDriver::start_scan(
      self.mem,
      service_uuids,
      on_peripheral,
    )
  }
  if !@JniRuntime.is_android() {
    return false
  }
  let adapter = match self.bluetooth_adapter() {
    Some(a) if a.is_enabled() => a
    _ => return false
  }
  let scanner = match adapter.bluetooth_le_scanner() {
    Some(s) => s
    None => return false
  }
  @caps_bluetooth.BleDriver::stop_scan(self)
  let target : AndroidBleScanTarget = {
    driver: self,
    filter_uuids: service_uuids,
    on_peripheral,
  }
  let cb = @AndroidBluetoothLe.ScanCallback::from_impl(target) catch {
    _ => return false
  }
  let args = m_android_ble_start_scan.borrow_args(1)
  let held_cb = cb.as_jobject()
  args.set_obj(0, held_cb)
  m_android_ble_start_scan.invoke_void(scanner, args)
  m_android_ble_start_scan.release_args()
  @JniRuntime.keepalive(held_cb)
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  self.active_scan_cb = Some(cb)
  true
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn stop_scan(self) {
  if self.headless {
    @caps_bluetooth.BleDriver::stop_scan(self.mem)
    return
  }
  match self.active_scan_cb {
    Some(cb) => {
      self.active_scan_cb = None
      match self.bluetooth_adapter() {
        Some(adapter) =>
          match adapter.bluetooth_le_scanner() {
            Some(scanner) => {
              let args = m_android_ble_stop_scan.borrow_args(1)
              let held_cb = cb.as_jobject()
              args.set_obj(0, held_cb)
              m_android_ble_stop_scan.invoke_void(scanner, args)
              m_android_ble_stop_scan.release_args()
              @JniRuntime.keepalive(held_cb)
              @JniRuntime.check_jni() catch {
                _ => ()
              }
            }
            None => ()
          }
        None => ()
      }
    }
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn connect(
  self,
  peripheral_id,
  on_result,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::connect(self.mem, peripheral_id, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Android BLE GATT requires Android JNI runtime"))
    return
  }
  let ctx = match resolve_android_context(self.context, self.activity) {
    Some(c) => c
    None => {
      on_result(Err("Android Context unavailable for BluetoothGatt"))
      return
    }
  }
  let adapter = match self.bluetooth_adapter() {
    Some(a) if a.is_enabled() => a
    _ => {
      on_result(Err("Android Bluetooth adapter is disabled or unavailable"))
      return
    }
  }
  let device = match self.discovered_devices.get(peripheral_id) {
    Some(d) => d
    None =>
      match adapter.get_remote_device(peripheral_id) {
        Some(d) => d
        None => {
          on_result(Err("unknown BLE peripheral '\{peripheral_id}'"))
          return
        }
      }
  }
  let state : AndroidBleGattState = {
    peripheral_id,
    gatt: None,
    callback: None,
    pending_connect: Some(on_result),
    pending_reads: Map([]),
    pending_writes: Map([]),
    subscriptions: Map([]),
  }
  let target : AndroidBleGattTarget = { driver: self, state, }
  let cb = @AndroidBluetooth.BluetoothGattCallback::from_impl(target) catch {
    err => {
      on_result(Err("failed to create BluetoothGattCallback: \{err}"))
      return
    }
  }
  state.callback = Some(cb)
  let args = m_android_ble_connect_gatt.borrow_args(3)
  let held_ctx = ctx.as_jobject()
  let held_cb = cb.as_jobject()
  args.set_obj(0, held_ctx)
  args.set_bool(1, false)
  args.set_obj(2, held_cb)
  let gatt_obj = m_android_ble_connect_gatt.invoke_obj(
    device.as_jobject(),
    args,
  )
  m_android_ble_connect_gatt.release_args()
  @JniRuntime.keepalive(held_ctx)
  @JniRuntime.keepalive(held_cb)
  @JniRuntime.check_jni() catch {
    err => {
      on_result(Err("BluetoothDevice.connectGatt failed: \{err}"))
      return
    }
  }
  match gatt_obj {
    Some(obj) => {
      state.gatt = Some(@AndroidBluetooth.BluetoothGatt::from_jobject(obj))
      self.connections.set(peripheral_id, state)
    }
    None => on_result(Err("BluetoothDevice.connectGatt returned null"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn disconnect(
  self,
  peripheral_id,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::disconnect(self.mem, peripheral_id)
    return
  }
  match self.connections.get(peripheral_id) {
    Some(state) => {
      self.connections.remove(peripheral_id)
      ignore(state.callback)
      state.callback = None
      match state.gatt {
        Some(gatt) => {
          gatt.disconnect()
          gatt.close()
        }
        None => ()
      }
    }
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn read_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_result,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::read_characteristic(
      self.mem,
      peripheral_id,
      service_uuid,
      char_uuid,
      on_result,
    )
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Android BLE GATT requires Android JNI runtime"))
    return
  }
  let state = match self.connections.get(peripheral_id) {
    Some(s) => s
    None => {
      on_result(Err("BLE peripheral '\{peripheral_id}' is not connected"))
      return
    }
  }
  let gatt = match state.gatt {
    Some(g) => g
    None => {
      on_result(Err("BluetoothGatt handle missing"))
      return
    }
  }
  let ch = match
    android_ble_find_characteristic(gatt, service_uuid, char_uuid) {
    Some(c) => c
    None => {
      on_result(
        Err(
          "BLE characteristic '\{char_uuid}' not found in service '\{service_uuid}'",
        ),
      )
      return
    }
  }
  let key = android_ble_char_key(ch)
  state.pending_reads.set(key, on_result)
  if !gatt.read_characteristic(ch) {
    state.pending_reads.remove(key)
    on_result(Err("BluetoothGatt.readCharacteristic returned false"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn write_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  value,
  mode,
  on_result,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::write_characteristic(
      self.mem,
      peripheral_id,
      service_uuid,
      char_uuid,
      value,
      mode,
      on_result,
    )
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Android BLE GATT requires Android JNI runtime"))
    return
  }
  let state = match self.connections.get(peripheral_id) {
    Some(s) => s
    None => {
      on_result(Err("BLE peripheral '\{peripheral_id}' is not connected"))
      return
    }
  }
  let gatt = match state.gatt {
    Some(g) => g
    None => {
      on_result(Err("BluetoothGatt handle missing"))
      return
    }
  }
  let ch = match
    android_ble_find_characteristic(gatt, service_uuid, char_uuid) {
    Some(c) => c
    None => {
      on_result(
        Err(
          "BLE characteristic '\{char_uuid}' not found in service '\{service_uuid}'",
        ),
      )
      return
    }
  }
  let jbytes = match @JniRuntime.JByteArray::from_bytes(value) {
    Some(b) => b
    None => {
      on_result(Err("failed to allocate JNI byte array for BLE write"))
      return
    }
  }
  let write_type = match mode {
    @caps_bluetooth.BleWriteMode::WithoutResponse => 1
    @caps_bluetooth.BleWriteMode::WithResponse => 2
  }
  let key = android_ble_char_key(ch)
  state.pending_writes.set(key, on_result)
  let ok = if @AndroidBluetooth.BluetoothGatt::write_characteristic_array_byte_int_available() {
    let status = gatt.write_characteristic_array_byte_int(
      ch, jbytes, write_type,
    ) catch {
      _ => -1
    }
    status == 0
  } else {
    ch.set_write_type(write_type)
    ignore(ch.set_value_array_byte(jbytes))
    gatt.write_characteristic(ch)
  }
  if !ok {
    state.pending_writes.remove(key)
    on_result(Err("BluetoothGatt.writeCharacteristic failed"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn subscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_notify,
) {
  if self.headless {
    return @caps_bluetooth.BleDriver::subscribe_characteristic(
      self.mem,
      peripheral_id,
      service_uuid,
      char_uuid,
      on_notify,
    )
  }
  if !@JniRuntime.is_android() {
    return false
  }
  let state = match self.connections.get(peripheral_id) {
    Some(s) => s
    None => return false
  }
  let gatt = match state.gatt {
    Some(g) => g
    None => return false
  }
  let ch = match
    android_ble_find_characteristic(gatt, service_uuid, char_uuid) {
    Some(c) => c
    None => return false
  }
  if !gatt.set_characteristic_notification(ch, true) {
    return false
  }
  state.subscriptions.set(android_ble_char_key(ch), on_notify)
  android_ble_write_cccd(gatt, ch, true)
  true
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn unsubscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::unsubscribe_characteristic(
      self.mem,
      peripheral_id,
      service_uuid,
      char_uuid,
    )
    return
  }
  match self.connections.get(peripheral_id) {
    Some(state) =>
      match state.gatt {
        Some(gatt) =>
          match android_ble_find_characteristic(gatt, service_uuid, char_uuid) {
            Some(ch) => {
              state.subscriptions.remove(android_ble_char_key(ch))
              ignore(gatt.set_characteristic_notification(ch, false))
              android_ble_write_cccd(gatt, ch, false)
            }
            None => ()
          }
        None => ()
      }
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn start_advertising(
  self,
  local_name,
  services,
) {
  if self.headless {
    return @caps_bluetooth.BleDriver::start_advertising(
      self.mem,
      local_name,
      services,
    )
  }
  if !@JniRuntime.is_android() {
    return false
  }
  let adapter = match self.bluetooth_adapter() {
    Some(a) if a.is_enabled() && a.is_multiple_advertisement_supported() => a
    _ => return false
  }
  let advertiser = match adapter.bluetooth_le_advertiser() {
    Some(adv) => adv
    None => return false
  }
  @caps_bluetooth.BleDriver::stop_advertising(self)
  let settings = match
    @AndroidBluetoothLe.AdvertiseSettings_Builder::new()
    .set_advertise_mode(1)
    .set_connectable(true)
    .set_timeout(0)
    .set_tx_power_level(2)
    .build() {
    Some(s) => s
    None => return false
  }
  let data_builder = @AndroidBluetoothLe.AdvertiseData_Builder::new().set_include_device_name(
    local_name != "",
  )
  for svc in services {
    let p_args = m_android_parcel_uuid_from_str.borrow_args(1)
    p_args.set_string(0, svc.uuid)
    let pu_opt = m_android_parcel_uuid_from_str.invoke_static_obj(p_args)
    p_args.drop_locals()
    m_android_parcel_uuid_from_str.release_args()
    match pu_opt {
      Some(pu) => {
        let a_args = m_android_ble_adv_add_uuid.borrow_args(1)
        a_args.set_obj(0, pu)
        ignore(
          m_android_ble_adv_add_uuid.invoke_obj(
            data_builder.as_jobject(),
            a_args,
          ),
        )
        m_android_ble_adv_add_uuid.release_args()
        @JniRuntime.keepalive(pu)
      }
      None => ()
    }
  }
  let adv_data = match data_builder.build() {
    Some(d) => d
    None => return false
  }
  let adv_cb = @AndroidBluetoothLe.AdvertiseCallback::new()
  let args = m_android_ble_start_adv.borrow_args(3)
  let held_s = settings.as_jobject()
  let held_d = adv_data.as_jobject()
  let held_c = adv_cb.as_jobject()
  args.set_obj(0, held_s)
  args.set_obj(1, held_d)
  args.set_obj(2, held_c)
  m_android_ble_start_adv.invoke_void(advertiser, args)
  m_android_ble_start_adv.release_args()
  @JniRuntime.keepalive(held_s)
  @JniRuntime.keepalive(held_d)
  @JniRuntime.keepalive(held_c)
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  self.active_adv_cb = Some(adv_cb)
  true
}

///|
pub impl @caps_bluetooth.BleDriver for AndroidBleDriver with fn stop_advertising(
  self,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::stop_advertising(self.mem)
    return
  }
  match self.active_adv_cb {
    Some(cb) => {
      self.active_adv_cb = None
      match self.bluetooth_adapter() {
        Some(adapter) =>
          match adapter.bluetooth_le_advertiser() {
            Some(advertiser) => {
              let args = m_android_ble_stop_adv.borrow_args(1)
              let held_c = cb.as_jobject()
              args.set_obj(0, held_c)
              m_android_ble_stop_adv.invoke_void(advertiser, args)
              m_android_ble_stop_adv.release_args()
              @JniRuntime.keepalive(held_c)
              @JniRuntime.check_jni() catch {
                _ => ()
              }
            }
            None => ()
          }
        None => ()
      }
    }
    None => ()
  }
}
