///|
/// Platform implementation of `opraying/caps/Bluetooth` (TvOsBluetoothDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsBluetoothDriver {
  priv headless : Bool
  priv mem : @caps_bluetooth.MemoryBleDriver?
  priv mut central : @CoreBluetooth.CBCentralManager?
  priv mut central_delegate : @CoreBluetooth.CBCentralManagerDelegate?
  priv mut scan_cb : ((@caps_bluetooth.BlePeripheral) -> Unit)?
  priv discovered : Map[String, @CoreBluetooth.CBPeripheral]
  priv connect_cbs : Map[String, (Result[Unit, String]) -> Unit]
  priv mut last_err : String?
}

///|
pub fn TvOsBluetoothDriver::new(
  headless~ : Bool = false,
) -> TvOsBluetoothDriver {
  let mem = if headless {
    Some(@caps_bluetooth.MemoryBleDriver::new())
  } else {
    None
  }
  {
    headless,
    mem,
    central: None,
    central_delegate: None,
    scan_cb: None,
    discovered: Map([]),
    connect_cbs: Map([]),
    last_err: None,
  }
}

///|
pub fn TvOsBluetoothDriver::last_error(self : TvOsBluetoothDriver) -> String? {
  self.last_err
}

///|
/// Explicit Result-returning peripheral advertising entry point for callers
/// expecting `Err` on Central-only tvOS.
pub fn TvOsBluetoothDriver::start_peripheral_advertising(
  self : TvOsBluetoothDriver,
  name : String,
  services : Array[@caps_bluetooth.BleServiceSpec],
) -> Result[Unit, String] {
  ignore(name)
  ignore(services)
  self.last_err = Some(TVOS_BLE_CENTRAL_ONLY_MSG)
  Err(TVOS_BLE_CENTRAL_ONLY_MSG)
}

///|
fn TvOsBluetoothDriver::ensure_central(
  self : TvOsBluetoothDriver,
) -> @CoreBluetooth.CBCentralManager? {
  if self.headless {
    return None
  }
  match self.central {
    Some(c) => {
      ignore(self.central_delegate)
      Some(c)
    }
    None => {
      if @CoreBluetooth.CBCentralManager::static_class() is None {
        return None
      }
      let decl = @Objc2Runtime.ClassDecl::new(
        tvos_next_objc_class_name("CapsTvOsBleCentralDelegate"),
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
          match self.connect_cbs.get(id) {
            Some(cb) => {
              ignore(self.connect_cbs.remove(id))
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
          match self.connect_cbs.get(id) {
            Some(cb) => {
              ignore(self.connect_cbs.remove(id))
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
          @CoreBluetooth.CBCentralManager::new_with_delegate_queue(delegate=del)
        }
        None => @CoreBluetooth.CBCentralManager::new_with_delegate_queue()
      }
      self.central = Some(central)
      Some(central)
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn is_powered_on(
  self,
) {
  match self.mem {
    Some(m) => @caps_bluetooth.BleDriver::is_powered_on(m)
    None =>
      match self.ensure_central() {
        Some(c) =>
          c.as_cbmanager().state() ==
          @CoreBluetooth.CBManagerState::powered_on()
        None => false
      }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn start_scan(
  self,
  service_uuids,
  on_device,
) {
  match self.mem {
    Some(m) =>
      return @caps_bluetooth.BleDriver::start_scan(m, service_uuids, on_device)
    None => ()
  }
  match self.ensure_central() {
    Some(c) => {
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
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn stop_scan(
  self,
) {
  match self.mem {
    Some(m) => {
      @caps_bluetooth.BleDriver::stop_scan(m)
      return
    }
    None => ()
  }
  self.scan_cb = None
  match self.central {
    Some(c) => c.stop_scan()
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn connect(
  self,
  peripheral_id,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_bluetooth.BleDriver::connect(m, peripheral_id, on_result)
      return
    }
    None => ()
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
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn disconnect(
  self,
  peripheral_id,
) {
  match self.mem {
    Some(m) => {
      @caps_bluetooth.BleDriver::disconnect(m, peripheral_id)
      return
    }
    None => ()
  }
  match (self.central, self.discovered.get(peripheral_id)) {
    (Some(c), Some(p)) => c.cancel_peripheral_connection(p)
    _ => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn read_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_bluetooth.BleDriver::read_characteristic(
        m, peripheral_id, service_uuid, char_uuid, on_result,
      )
      return
    }
    None => ()
  }
  match self.discovered.get(peripheral_id) {
    None => on_result(Err("ble peripheral not connected: \{peripheral_id}"))
    Some(p) => {
      ignore(service_uuid)
      ignore(char_uuid)
      p.discover_services()
      on_result(Err("ble characteristic read pending GATT discovery"))
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn write_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  data,
  mode,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_bluetooth.BleDriver::write_characteristic(
        m, peripheral_id, service_uuid, char_uuid, data, mode, on_result,
      )
      return
    }
    None => ()
  }
  ignore(service_uuid)
  ignore(char_uuid)
  ignore(data)
  ignore(mode)
  match self.discovered.get(peripheral_id) {
    None => on_result(Err("ble peripheral not connected: \{peripheral_id}"))
    Some(_) => on_result(Err("ble characteristic write pending GATT discovery"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn subscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
  on_value,
) {
  match self.mem {
    Some(m) =>
      @caps_bluetooth.BleDriver::subscribe_characteristic(
        m, peripheral_id, service_uuid, char_uuid, on_value,
      )
    None => {
      ignore(peripheral_id)
      ignore(service_uuid)
      ignore(char_uuid)
      ignore(on_value)
      false
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn unsubscribe_characteristic(
  self,
  peripheral_id,
  service_uuid,
  char_uuid,
) {
  match self.mem {
    Some(m) =>
      @caps_bluetooth.BleDriver::unsubscribe_characteristic(
        m, peripheral_id, service_uuid, char_uuid,
      )
    None => {
      ignore(peripheral_id)
      ignore(service_uuid)
      ignore(char_uuid)
    }
  }
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn start_advertising(
  self,
  name,
  services,
) {
  ignore(name)
  ignore(services)
  // tvOS CoreBluetooth is strictly Central-only; CBPeripheralManager advertising is absent.
  self.last_err = Some(TVOS_BLE_CENTRAL_ONLY_MSG)
  false
}

///|
pub impl @caps_bluetooth.BleDriver for TvOsBluetoothDriver with fn stop_advertising(
  _self,
) {
  ()
}

// ============================================================================
// 6. TvOsLocationDriver (Single-fix `CoreLocation`; continuous/background unsupported)
// ============================================================================

///|
fn tvos_coords_from_cl(
  loc : @CoreLocation.CLLocation,
) -> @caps_location.Coordinates {
  @apple_common.apple_coords_from_cl(loc)
}

///|
