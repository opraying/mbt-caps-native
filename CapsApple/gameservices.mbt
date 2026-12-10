///|
/// Shared Apple-family implementation of `opraying/caps/GameServices` over
/// `GameKit` (`GKLocalPlayer`, `GKAchievement`, `GKLeaderboard`, `GKAccessPoint`).

///|
pub struct AppleGameServicesDriver {
  headless : Bool
  runtime_available : Bool
  mem : @caps_gameservices.MemoryGameServicesDriver
  fb : &@caps_gameservices.GameServicesDriver
}

///|
pub fn AppleGameServicesDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleGameServicesDriver {
  let mem = @caps_gameservices.MemoryGameServicesDriver::new(available=true)
  { headless, runtime_available, mem, fb: mem, }
}

///|
fn AppleGameServicesDriver::is_native_active(
  self : AppleGameServicesDriver,
) -> Bool {
  !self.headless &&
  self.runtime_available &&
  @GameKit.GKLocalPlayer::static_class() is Some(_)
}

///|
pub fn AppleGameServicesDriver::fallback(
  self : AppleGameServicesDriver,
) -> @caps_gameservices.MemoryGameServicesDriver {
  self.mem
}

///|
/// `GKLocalPlayer.local.isAuthenticated` (false when headless or unsigned CLI).
pub fn AppleGameServicesDriver::is_gamekit_authenticated(
  self : AppleGameServicesDriver,
) -> Bool {
  self.is_native_active() &&
  apple_has_app_bundle() &&
  @GameKit.GKLocalPlayer::local_player().is_authenticated()
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn is_available(
  self,
) {
  if self.headless {
    return self.fb.is_available()
  }
  self.is_native_active()
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn authenticate(
  self,
) {
  if self.headless {
    return self.fb.authenticate()
  }
  if self.is_gamekit_authenticated() {
    let p = @GameKit.GKLocalPlayer::local_player().as_gkplayer()
    Ok({
      player_id: p.game_player_id(),
      display_name: p.display_name(),
      avatar_url: None,
      authenticated: true,
    })
  } else {
    Err("GameKit local player is not authenticated")
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn report_achievement(
  self,
  id,
  percent,
) {
  if self.headless {
    return self.fb.report_achievement(id, percent)
  }
  if id.trim().to_owned() == "" {
    return Err("achievement id must not be empty")
  }
  if !self.is_gamekit_authenticated() {
    return Err("GameKit local player is not authenticated")
  }
  let clamped = if percent < 0.0 {
    0.0
  } else if percent > 100.0 {
    100.0
  } else {
    percent
  }
  let ach = @GameKit.GKAchievement::alloc().init_with_identifier(
    Some(@Foundation.NSString::of(id)),
  )
  ach.set_percent_complete(clamped)
  let arr = @Foundation.NSArrayOf::from_array([ach][:])
  let done : Ref[Bool] = { val: false, }
  let err_msg : Ref[String?] = { val: None, }
  @GameKit.GKAchievement::report_achievements(arr, fn(err_opt) {
    match err_opt {
      Some(e) => err_msg.val = Some("GameKit achievement report failed: \{e}")
      None => ()
    }
    done.val = true
  })
  let mut ticks = 0
  while !done.val && ticks < 50 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  match err_msg.val {
    Some(e) => Err(e)
    None =>
      Ok(@caps_gameservices.AchievementProgress::from_percent(id, clamped))
  }
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn submit_score(
  self,
  board,
  score,
) {
  if self.headless {
    return self.fb.submit_score(board, score)
  }
  if board.trim().to_owned() == "" {
    return Err("leaderboard id must not be empty")
  }
  if !self.is_gamekit_authenticated() {
    return Err("GameKit local player is not authenticated")
  }
  let player = @GameKit.GKLocalPlayer::local_player().as_gkplayer()
  let ids = @Foundation.NSArrayOf::from_array(
    [@Foundation.NSString::of(board)][:],
  )
  let done : Ref[Bool] = { val: false, }
  let res : Ref[Result[Unit, String]] = {
    val: Err("GameKit submitScore timed out"),
  }
  @GameKit.GKLeaderboard::load_leaderboards_with_ids(Some(ids), fn(
    boards_opt,
    err_opt,
  ) {
    match err_opt {
      Some(e) => {
        res.val = Err("GameKit loadLeaderboards failed: \{e}")
        done.val = true
        return
      }
      None => ()
    }
    let mut found = false
    match boards_opt {
      Some(boards) =>
        for obj in boards.iter() {
          match @GameKit.GKLeaderboard::cast(obj) {
            Some(lb) => {
              found = true
              lb.submit_score(score, context=0UL, player~, completion_handler=fn(
                sub_err,
              ) {
                match sub_err {
                  Some(e) => res.val = Err("GameKit submitScore failed: \{e}")
                  None => res.val = Ok(())
                }
                done.val = true
              })
              break
            }
            None => ()
          }
        }
      None => ()
    }
    if !found {
      res.val = Err("GameKit leaderboard not found: \{board}")
      done.val = true
    }
  })
  let mut ticks = 0
  while !done.val && ticks < 150 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  res.val
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn load_scores(
  self,
  board,
  scope,
  span,
  limit,
) {
  if self.headless {
    return self.fb.load_scores(board, scope, span, limit)
  }
  if board.trim().to_owned() == "" {
    return Err("leaderboard id must not be empty")
  }
  if !self.is_gamekit_authenticated() {
    return Err("GameKit local player is not authenticated")
  }
  let player_scope : @GameKit.GKLeaderboardPlayerScope = match scope {
    Global => @Objc2Runtime.enum_from_i64(0L)
    Friends => @Objc2Runtime.enum_from_i64(1L)
  }
  let time_scope : @GameKit.GKLeaderboardTimeScope = match span {
    Today => @Objc2Runtime.enum_from_i64(0L)
    Week => @Objc2Runtime.enum_from_i64(1L)
    AllTime => @Objc2Runtime.enum_from_i64(2L)
  }
  let count = if limit <= 0 {
    10L
  } else if limit > 100 {
    100L
  } else {
    limit.to_int64()
  }
  let range : @Foundation.NSRange = {
    location: 1UL,
    length: count.reinterpret_as_uint64(),
  }
  let ids = @Foundation.NSArrayOf::from_array(
    [@Foundation.NSString::of(board)][:],
  )
  let done : Ref[Bool] = { val: false, }
  let res : Ref[Result[Array[@caps_gameservices.LeaderboardEntry], String]] = {
    val: Err("GameKit loadScores timed out"),
  }
  @GameKit.GKLeaderboard::load_leaderboards_with_ids(Some(ids), fn(
    boards_opt,
    err_opt,
  ) {
    match err_opt {
      Some(e) => {
        res.val = Err("GameKit loadLeaderboards failed: \{e}")
        done.val = true
        return
      }
      None => ()
    }
    let mut found = false
    match boards_opt {
      Some(boards) =>
        for obj in boards.iter() {
          match @GameKit.GKLeaderboard::cast(obj) {
            Some(lb) => {
              found = true
              lb.load_entries_for_player_scope(
                player_scope,
                time_scope~,
                range~,
                completion_handler=fn(
                  _local_entry,
                  entries_opt,
                  _total,
                  e_opt,
                ) {
                  match e_opt {
                    Some(e) => res.val = Err("GameKit loadEntries failed: \{e}")
                    None => {
                      let out : Array[@caps_gameservices.LeaderboardEntry] = []
                      match entries_opt {
                        Some(arr) =>
                          for item in arr.iter() {
                            match @GameKit.GKLeaderboardEntry::cast(item) {
                              Some(entry) => {
                                let pl = entry.player()
                                let sc = entry.score()
                                out.push({
                                  rank: entry.rank().to_int(),
                                  player_id: pl.game_player_id(),
                                  display_name: pl.display_name(),
                                  score: sc,
                                  formatted_score: sc.to_string(),
                                  timestamp_ms: (@Foundation.NSDate::date().time_interval_since1970() *
                                  1000.0).to_int64(),
                                })
                              }
                              None => ()
                            }
                          }
                        None => ()
                      }
                      res.val = Ok(out)
                    }
                  }
                  done.val = true
                },
              )
              break
            }
            None => ()
          }
        }
      None => ()
    }
    if !found {
      res.val = Err("GameKit leaderboard not found: \{board}")
      done.val = true
    }
  })
  let mut ticks = 0
  while !done.val && ticks < 150 {
    @Foundation.NSRunLoop::current_run_loop().run_until_date(
      @Foundation.NSDate::date_with_time_interval_since_now(0.01),
    )
    ticks += 1
  }
  res.val
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn show_achievements_overlay(
  self,
) {
  if self.headless {
    return self.fb.show_achievements_overlay()
  }
  if !self.is_gamekit_authenticated() ||
    @GameKit.GKAccessPoint::static_class() is None {
    return false
  }
  let state : @GameKit.GKGameCenterViewControllerState = @Objc2Runtime.enum_from_i64(
    2L,
  )
  @GameKit.GKAccessPoint::shared().trigger_access_point_with_state(state, handler=fn() {
    ()
  })
  true
}

///|
pub impl @caps_gameservices.GameServicesDriver for AppleGameServicesDriver with fn show_leaderboard_overlay(
  self,
  board,
) {
  if self.headless {
    return self.fb.show_leaderboard_overlay(board)
  }
  if board.trim().to_owned() == "" ||
    !self.is_gamekit_authenticated() ||
    @GameKit.GKAccessPoint::static_class() is None {
    return false
  }
  let state : @GameKit.GKGameCenterViewControllerState = @Objc2Runtime.enum_from_i64(
    1L,
  )
  @GameKit.GKAccessPoint::shared().trigger_access_point_with_state(state, handler=fn() {
    ()
  })
  true
}
