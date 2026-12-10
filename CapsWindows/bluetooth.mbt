///|
/// Platform implementation of `opraying/caps/Bluetooth` (WindowsBleDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsBleDriver {
  priv headless : Bool
  priv fallback : @caps_bluetooth.MemoryBleDriver
}

///|
/// Create a new `WindowsBleDriver`.
pub fn WindowsBleDriver::new(headless~ : Bool = false) -> WindowsBleDriver {
  { headless, fallback: @caps_bluetooth.MemoryBleDriver::new(), }
}

///|
/// Access the underlying `MemoryBleDriver` for test simulation.
pub fn WindowsBleDriver::fallback(
  self : WindowsBleDriver,
) -> @caps_bluetooth.MemoryBleDriver {
  self.fallback
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn is_powered_on(
  self,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::is_powered_on(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn start_scan(
  self,
  service_uuids,
  on_found,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::start_scan(
      self.fallback,
      service_uuids,
      on_found,
    )
  } else {
    false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn stop_scan(self) {
  if self.headless {
    @caps_bluetooth.BleDriver::stop_scan(self.fallback)
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn connect(
  self,
  id,
  cb,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::connect(self.fallback, id, cb)
  } else {
    cb(Err("Windows WinRT Bluetooth LE GATT is not yet bound"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn disconnect(
  self,
  id,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::disconnect(self.fallback, id)
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn read_characteristic(
  self,
  periph,
  svc,
  chr,
  cb,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::read_characteristic(
      self.fallback,
      periph,
      svc,
      chr,
      cb,
    )
  } else {
    cb(Err("Windows WinRT Bluetooth LE GATT is not yet bound"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn write_characteristic(
  self,
  periph,
  svc,
  chr,
  data,
  mode,
  cb,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::write_characteristic(
      self.fallback,
      periph,
      svc,
      chr,
      data,
      mode,
      cb,
    )
  } else {
    cb(Err("Windows WinRT Bluetooth LE GATT is not yet bound"))
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn subscribe_characteristic(
  self,
  periph,
  svc,
  chr,
  cb,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::subscribe_characteristic(
      self.fallback,
      periph,
      svc,
      chr,
      cb,
    )
  } else {
    false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn unsubscribe_characteristic(
  self,
  periph,
  svc,
  chr,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::unsubscribe_characteristic(
      self.fallback,
      periph,
      svc,
      chr,
    )
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn start_advertising(
  self,
  name,
  services,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::start_advertising(self.fallback, name, services)
  } else {
    false
  }
}

///|
pub impl @caps_bluetooth.BleDriver for WindowsBleDriver with fn stop_advertising(
  self,
) {
  if self.headless {
    @caps_bluetooth.BleDriver::stop_advertising(self.fallback)
  }
}

// ---------------------------------------------------------------------------
// 5. WindowsNfcDriver
// ---------------------------------------------------------------------------

///|
/// Windows NFC / Proximity / PC-SC bridge with `MemoryNfcDriver` fallback.
