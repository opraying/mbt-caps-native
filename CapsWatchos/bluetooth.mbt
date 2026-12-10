///|
/// Platform implementation of `opraying/caps/Bluetooth` (WatchOsBluetoothDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsBluetoothDriver {
  mut central : @CoreBluetooth.CBCentralManager?
  mut central_delegate : @CoreBluetooth.CBCentralManagerDelegate?
  mut scan_cb : ((@caps_bluetooth.BlePeripheral) -> Unit)?
  discovered : Map[String, @CoreBluetooth.CBPeripheral]
  connect_cbs : Map[String, (Result[Unit, String]) -> Unit]
}

///|
pub fn WatchOsBluetoothDriver::new() -> WatchOsBluetoothDriver {
  {
    central: None,
    central_delegate: None,
    scan_cb: None,
    discovered: Map([]),
    connect_cbs: Map([]),
  }
}

///|
fn WatchOsBluetoothDriver::ensure_central(
  self : WatchOsBluetoothDriver,
) -> @CoreBluetooth.CBCentralManager? {
  // Creating `CBCentralManager` inside an unbundled macOS CLI binary without
  // `NSBluetoothAlwaysUsageDescription` can trigger macOS TCC abort.
  if @CoreBluetooth.CBCentralManager::static_class() is None ||
    (!is_watchkit_available() && !watchos_has_app_bundle()) {
    return None
  }
  match self.central {
    Some(c) => Some(c)
    None => {
      let decl = @Objc2Runtime.ClassDecl::new(
        watchos_next_class_name("HoltWatchBleCentralDelegate"),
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
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn is_powered_on(
  self,
) {
  match self.ensure_central() {
    Some(c) =>
      c.as_cbmanager().state() == @CoreBluetooth.CBManagerState::powered_on()
    None => false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn start_scan(
  self,
  service_uuids,
  on_device,
) {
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
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn stop_scan(
  self,
) {
  self.scan_cb = None
  match self.central {
    Some(c) => c.stop_scan()
    None => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn connect(
  self,
  peripheral_id,
  on_result,
) {
  match (self.ensure_central(), self.discovered.get(peripheral_id)) {
    (Some(c), Some(p)) => {
      self.connect_cbs.set(peripheral_id, on_result)
      c.connect_peripheral(p)
    }
    (None, _) =>
      on_result(Err("CoreBluetooth CBCentralManager unavailable on this host"))
    (Some(_), None) =>
      on_result(Err("ble peripheral not discovered: \{peripheral_id}"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn disconnect(
  self,
  peripheral_id,
) {
  match (self.central, self.discovered.get(peripheral_id)) {
    (Some(c), Some(p)) => c.cancel_peripheral_connection(p)
    _ => ()
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn read_characteristic(
  self,
  peripheral_id,
  _service_uuid,
  char_uuid,
  on_result,
) {
  match self.discovered.get(peripheral_id) {
    None => on_result(Err("ble peripheral not connected: \{peripheral_id}"))
    Some(_) =>
      on_result(
        Err(
          "ble GATT characteristic \{char_uuid} requires discovered CBService",
        ),
      )
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn write_characteristic(
  self,
  peripheral_id,
  _service_uuid,
  char_uuid,
  _data,
  _mode,
  on_result,
) {
  match self.discovered.get(peripheral_id) {
    None => on_result(Err("ble peripheral not connected: \{peripheral_id}"))
    Some(_) =>
      on_result(
        Err(
          "ble GATT characteristic \{char_uuid} requires discovered CBService",
        ),
      )
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn subscribe_characteristic(
  _self,
  _peripheral_id,
  _service_uuid,
  _char_uuid,
  _on_data,
) {
  false
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn unsubscribe_characteristic(
  _self,
  _peripheral_id,
  _service_uuid,
  _char_uuid,
) {
  ()
}

///|
/// watchOS CoreBluetooth is Central-only: BLE peripheral advertising is unsupported.
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn start_advertising(
  _self,
  _local_name,
  _services,
) {
  false
}

///|
pub impl @caps_bluetooth.BleDriver for WatchOsBluetoothDriver with fn stop_advertising(
  _self,
) {
  ()
}

// ============================================================================
// 7. Auth (`AuthenticationServices` Sign in with Apple + OAuth)
// ============================================================================

///|
