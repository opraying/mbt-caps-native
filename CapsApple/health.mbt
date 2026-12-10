///|
/// Shared Apple-family `HealthKit` (`HKHealthStore`) + `CoreMotion` live stream
/// implementation of `opraying/caps/Health` (`AppleHealthDriver`), shared between
/// watchOS and iOS (and guarded dynamically via `static_class()` on platforms
/// without HealthKit).

///|
priv enum AppleHealthWatch {
  Pedometer(@CoreMotion.CMPedometer)
  Activity(@CoreMotion.CMMotionActivityManager)
  Altimeter(@CoreMotion.CMAltimeter)
}

///|
pub struct AppleHealthDriver {
  headless : Bool
  mem : @caps_health.MemoryHealthDriver
  fb : &@caps_health.HealthDriver
  mut store : @HealthKit.HKHealthStore?
  mut next_watch_id : Int64
  priv watches : Map[Int64, AppleHealthWatch]
}

///|
pub fn AppleHealthDriver::new(headless~ : Bool = false) -> AppleHealthDriver {
  let mem = @caps_health.MemoryHealthDriver::new(available=true)
  { headless, mem, fb: mem, store: None, next_watch_id: 1L, watches: Map([]), }
}

///|
pub fn AppleHealthDriver::fallback(
  self : AppleHealthDriver,
) -> @caps_health.MemoryHealthDriver {
  self.mem
}

///|
fn apple_health_quantity_id(kind : @caps_health.HealthMetricKind) -> String? {
  match kind {
    Steps => @HealthKit.hk_quantity_type_identifier_step_count()
    DistanceMeters =>
      @HealthKit.hk_quantity_type_identifier_distance_walking_running()
    ActiveCaloriesKcal =>
      @HealthKit.hk_quantity_type_identifier_active_energy_burned()
    HeartRateBpm => @HealthKit.hk_quantity_type_identifier_heart_rate()
    FloorsClimbed => @HealthKit.hk_quantity_type_identifier_flights_climbed()
    BodyMassKg => @HealthKit.hk_quantity_type_identifier_body_mass()
    BloodOxygenPct => @HealthKit.hk_quantity_type_identifier_oxygen_saturation()
    SleepMinutes | Workout => None
  }
}

///|
fn apple_health_hk_unit(
  kind : @caps_health.HealthMetricKind,
) -> @HealthKit.HKUnit? {
  match kind {
    Steps | FloorsClimbed => Some(@HealthKit.HKUnit::count_unit())
    DistanceMeters => Some(@HealthKit.HKUnit::meter_unit())
    ActiveCaloriesKcal => Some(@HealthKit.HKUnit::kilocalorie_unit())
    HeartRateBpm =>
      Some(
        @HealthKit.HKUnit::count_unit().unit_divided_by_unit(
          @HealthKit.HKUnit::minute_unit(),
        ),
      )
    BodyMassKg =>
      Some(
        @HealthKit.HKUnit::gram_unit_with_metric_prefix(
          @Objc2Runtime.enum_from_i64(@HealthKit.HKMetricPrefixKilo),
        ),
      )
    BloodOxygenPct => Some(@HealthKit.HKUnit::percent_unit())
    SleepMinutes | Workout => None
  }
}

///|
fn AppleHealthDriver::ensure_store(
  self : AppleHealthDriver,
) -> @HealthKit.HKHealthStore? {
  if @HealthKit.HKHealthStore::static_class() is None ||
    !@HealthKit.HKHealthStore::is_health_data_available() {
    return None
  }
  match self.store {
    Some(s) => Some(s)
    None => {
      let s = @HealthKit.HKHealthStore::new()
      self.store = Some(s)
      Some(s)
    }
  }
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn is_available(
  self,
) {
  if self.headless {
    return self.fb.is_available()
  }
  @HealthKit.HKHealthStore::static_class() is Some(_) &&
  @HealthKit.HKHealthStore::is_health_data_available()
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if self.headless {
    return self.fb.request_permissions(kinds, mode)
  }
  guard self.ensure_store() is Some(store) else {
    return Err("HealthKit is unavailable on this host")
  }
  if !apple_has_app_bundle() {
    return Err("HealthKit authorization requires a signed Apple app bundle")
  }
  let share_arr : Array[@HealthKit.HKSampleType] = []
  let read_arr : Array[@HealthKit.HKObjectType] = []
  for kind in kinds {
    match kind {
      Workout => {
        let wt = @HealthKit.HKObjectType::workout_type()
        if mode.allows_write() {
          share_arr.push(wt.as_hksampletype())
        }
        if mode.allows_read() {
          read_arr.push(wt.as_hkobjecttype())
        }
      }
      _ =>
        match apple_health_quantity_id(kind) {
          Some(qid) =>
            match @HealthKit.HKObjectType::quantity_type_for_identifier(qid) {
              Some(qt) => {
                if mode.allows_write() {
                  share_arr.push(qt.as_hksampletype())
                }
                if mode.allows_read() {
                  read_arr.push(qt.as_hkobjecttype())
                }
              }
              None => ()
            }
          None => ()
        }
    }
  }
  let share_set = if share_arr.is_empty() {
    None
  } else {
    Some(@Foundation.NSSetOf::from_array(share_arr[:]))
  }
  let read_set = if read_arr.is_empty() {
    None
  } else {
    Some(@Foundation.NSSetOf::from_array(read_arr[:]))
  }
  let done : Ref[Bool] = { val: false, }
  let res : Ref[Result[Bool, String]] = {
    val: Err("HealthKit authorization timed out"),
  }
  store.request_authorization_to_share_types(share_set, read_types=read_set, completion=fn(
    ok,
    err_opt,
  ) {
    match err_opt {
      Some(err) => res.val = Err("HealthKit authorization error: \{err}")
      None => res.val = Ok(ok)
    }
    done.val = true
  })
  let mut ticks = 0
  while !done.val && ticks < 200 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  res.val
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn query_samples(
  self,
  kind,
  from_ms,
  to_ms,
) {
  if self.headless {
    return self.fb.query_samples(kind, from_ms, to_ms)
  }
  if !apple_has_app_bundle() {
    return Err("HealthKit queries require a signed Apple app bundle")
  }
  guard self.ensure_store() is Some(store) else {
    return Err("HealthKit is unavailable on this host")
  }
  guard apple_health_quantity_id(kind) is Some(qid) else {
    return Err(
      "HealthKit sample query unsupported for metric: \{kind.wire_name()}",
    )
  }
  guard @HealthKit.HKObjectType::quantity_type_for_identifier(qid) is Some(qt) else {
    return Err("HealthKit quantity type unavailable: \{qid}")
  }
  guard apple_health_hk_unit(kind) is Some(hk_unit) else {
    return Err("HealthKit unit unavailable for metric: \{kind.wire_name()}")
  }
  let start_date = @Foundation.NSDate::date_with_time_interval_since1970(
    from_ms.to_double() / 1000.0,
  )
  let end_date = @Foundation.NSDate::date_with_time_interval_since1970(
    to_ms.to_double() / 1000.0,
  )
  let pred = @HealthKit.HKQuery::predicate_for_samples_with_start_date(
    start_date~,
    end_date~,
  )
  let done : Ref[Bool] = { val: false, }
  let result : Ref[Result[Array[@caps_health.HealthSample], String]] = {
    val: Err("HealthKit HKSampleQuery timed out"),
  }
  let query = @HealthKit.HKSampleQuery::alloc().init_with_sample_type(
    qt.as_hksampletype(),
    predicate=Some(pred),
    limit=256UL,
    sort_descriptors=None,
    results_handler=fn(_q, samples_opt, err_opt) {
      match err_opt {
        Some(err) => result.val = Err("HealthKit query failed: \{err}")
        None => {
          let out : Array[@caps_health.HealthSample] = []
          match samples_opt {
            Some(arr) =>
              for obj in arr.iter() {
                match @HealthKit.HKQuantitySample::cast(obj) {
                  Some(qs) => {
                    let s = qs.as_hksample()
                    let val = qs.quantity().double_value_for_unit(hk_unit)
                    let sm = (s.start_date().time_interval_since1970() * 1000.0).to_int64()
                    let em = (s.end_date().time_interval_since1970() * 1000.0).to_int64()
                    let uuid = qs.as_hkobject().uuid().uuid_string()
                    out.push(
                      @caps_health.HealthSample::new(
                        id=uuid,
                        kind,
                        val,
                        unit=kind.default_unit(),
                        sm,
                        em,
                      ),
                    )
                  }
                  None => ()
                }
              }
            None => ()
          }
          result.val = Ok(out)
        }
      }
      done.val = true
    },
  )
  store.execute_query(query.as_hkquery())
  let mut ticks = 0
  while !done.val && ticks < 200 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  result.val
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn write_sample(
  self,
  sample,
) {
  if self.headless {
    return self.fb.write_sample(sample)
  }
  if !apple_has_app_bundle() {
    return Err("HealthKit writes require a signed Apple app bundle")
  }
  guard self.ensure_store() is Some(store) else {
    return Err("HealthKit is unavailable on this host")
  }
  guard apple_health_quantity_id(sample.kind) is Some(qid) else {
    return Err(
      "HealthKit sample write unsupported for metric: \{sample.kind.wire_name()}",
    )
  }
  guard @HealthKit.HKObjectType::quantity_type_for_identifier(qid) is Some(qt) else {
    return Err("HealthKit quantity type unavailable: \{qid}")
  }
  guard apple_health_hk_unit(sample.kind) is Some(hk_unit) else {
    return Err(
      "HealthKit unit unavailable for metric: \{sample.kind.wire_name()}",
    )
  }
  let qty = @HealthKit.HKQuantity::quantity_with_unit(
    hk_unit,
    double_value=sample.value,
  )
  let start_date = @Foundation.NSDate::date_with_time_interval_since1970(
    sample.start_ms.to_double() / 1000.0,
  )
  let end_date = @Foundation.NSDate::date_with_time_interval_since1970(
    sample.end_ms.to_double() / 1000.0,
  )
  let hk_sample = @HealthKit.HKQuantitySample::quantity_sample_with_type(
    qt,
    quantity=qty,
    start_date~,
    end_date~,
  )
  let done : Ref[Bool] = { val: false, }
  let res : Ref[Result[@caps_health.HealthSample, String]] = {
    val: Err("HealthKit saveObject timed out"),
  }
  store.save_object(hk_sample.as_hkobject(), fn(ok, err_opt) {
    match err_opt {
      Some(err) => res.val = Err("HealthKit save failed: \{err}")
      None =>
        if ok {
          res.val = Ok(sample)
        } else {
          res.val = Err("HealthKit save returned false")
        }
    }
    done.val = true
  })
  let mut ticks = 0
  while !done.val && ticks < 200 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  res.val
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn watch_steps(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_steps(cb)
  }
  if !apple_has_app_bundle() ||
    @CoreMotion.CMPedometer::static_class() is None ||
    !@CoreMotion.CMPedometer::is_step_counting_available() {
    return Err(
      "CoreMotion CMPedometer step counting is unavailable on this host",
    )
  }
  let pedo = @CoreMotion.CMPedometer::new()
  let now = @Foundation.NSDate::date()
  pedo.start_pedometer_updates_from_date(now, with_handler=fn(data_opt, _err) {
    match data_opt {
      Some(d) => {
        let steps = d.number_of_steps().double_value().to_int64()
        let dist = match d.distance() {
          Some(n) => Some(n.double_value())
          None => None
        }
        let floors = match d.floors_ascended() {
          Some(n) => Some(n.double_value().to_int())
          None => None
        }
        let sm = (d.start_date().time_interval_since1970() * 1000.0).to_int64()
        let em = (d.end_date().time_interval_since1970() * 1000.0).to_int64()
        cb({
          steps,
          distance_m: dist,
          floors_ascended: floors,
          since_ms: sm,
          timestamp_ms: em,
          gap: false,
        })
      }
      None => ()
    }
  })
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.watches.set(id, Pedometer(pedo))
  Ok(id)
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn watch_activity(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_activity(cb)
  }
  if !apple_has_app_bundle() ||
    @CoreMotion.CMMotionActivityManager::static_class() is None ||
    !@CoreMotion.CMMotionActivityManager::is_activity_available() {
    return Err("CoreMotion CMMotionActivityManager is unavailable on this host")
  }
  let mgr = @CoreMotion.CMMotionActivityManager::new()
  let q = @Foundation.NSOperationQueue::main_queue()
  mgr.start_activity_updates_to_queue(q, with_handler=fn(act_opt) {
    match act_opt {
      Some(act) => {
        let is_run = act.running() catch { _ => false }
        let is_walk = act.walking() catch { _ => false }
        let is_cyc = act.cycling()
        let is_auto = act.automotive() catch { _ => false }
        let is_stat = act.stationary() catch { _ => false }
        let kind : @caps_health.MotionActivityKind = if is_run {
          Running
        } else if is_walk {
          Walking
        } else if is_cyc {
          Cycling
        } else if is_auto {
          Automotive
        } else if is_stat {
          Stationary
        } else {
          Unknown
        }
        cb(kind)
      }
      None => ()
    }
  })
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.watches.set(id, Activity(mgr))
  Ok(id)
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_pressure(cb)
  }
  if !apple_has_app_bundle() ||
    @CoreMotion.CMAltimeter::static_class() is None ||
    !@CoreMotion.CMAltimeter::is_relative_altitude_available() {
    return Err("CoreMotion CMAltimeter barometer is unavailable on this host")
  }
  let alt = @CoreMotion.CMAltimeter::new()
  let q = @Foundation.NSOperationQueue::main_queue()
  alt.start_relative_altitude_updates_to_queue(q, with_handler=fn(
    data_opt,
    _err,
  ) {
    match data_opt {
      Some(d) =>
        cb({
          pressure_pa: d.pressure().double_value() * 1000.0,
          relative_altitude_m: Some(d.relative_altitude().double_value()),
          timestamp_ms: (@Foundation.NSDate::date().time_interval_since1970() *
          1000.0).to_int64(),
        })
      None => ()
    }
  })
  let id = self.next_watch_id
  self.next_watch_id += 1L
  self.watches.set(id, Altimeter(alt))
  Ok(id)
}

///|
pub impl @caps_health.HealthDriver for AppleHealthDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    return self.fb.stop_watch(id)
  }
  match self.watches.get(id) {
    Some(w) => {
      match w {
        Pedometer(p) => p.stop_pedometer_updates()
        Activity(a) => a.stop_activity_updates()
        Altimeter(al) => al.stop_relative_altitude_updates()
      }
      self.watches.remove(id)
      true
    }
    None => false
  }
}
