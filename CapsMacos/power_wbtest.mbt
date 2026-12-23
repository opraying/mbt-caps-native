///|
test "the network and the lock screen are heard once for all who ask" {
  let woken = Ref(0)
  let driver = MacosPowerDriver::new(wake=() => woken.val += 1)
  let network : Array[@caps_power.NetworkStatus] = []
  let life : Array[@caps_power.PowerLifecycleEvent] = []
  for _ in 0..<2 {
    @caps_power.PowerDriver::on_network_change(driver, st => network.push(st))
    @caps_power.PowerDriver::on_lifecycle(driver, ev => life.push(ev))
  }
  assert_eq(driver.subs.length(), 5)
  let now = @caps_power.PowerDriver::network_status(driver)
  @Foundation.NSNotificationCenter::default_center().post_notification_name(
    "Objc2NetworkPathDidChange",
  )
  assert_eq(network, [now, now])
  let workspace = @AppKit.NSWorkspace::shared_workspace().notification_center()
  workspace.post_notification_name("NSWorkspaceWillSleepNotification")
  workspace.post_notification_name("NSWorkspaceDidWakeNotification")
  assert_eq(life, [Suspend, Suspend, Resume, Resume])
  assert_eq(woken.val, 3)
  for sub in driver.subs {
    sub.cancel()
  }
}

///|
test "the kind of network follows what carries it" {
  let path = fn(online : Bool, wired : Bool, wifi : Bool) {
    macos_network_status({
      online,
      expensive: false,
      constrained: false,
      wifi,
      cellular: false,
      wired,
    })
  }
  assert_eq(path(true, true, true).kind, Ethernet)
  assert_eq(path(true, false, true).kind, Wifi)
  assert_eq(path(true, false, false).kind, Other)
  assert_eq(path(false, false, false).kind, Offline)
}
