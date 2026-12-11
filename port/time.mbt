///|
/// One-to-one port of phira `prpr/src/time.rs` (GPL-3.0-only).
/// Time manager: syncs real time to music time. The clock is injected by the
/// host (JS: performance.now()) because MoonBit has no platform clock binding.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

pub struct TimeManager {
  adjust_time : Bool
  mut start_time : Double
  mut pause_time : Double?
  speed : Double
  force : Double
  mut wait : Double
}

/// new(speed, adjust_time, now): `now` is the host clock in seconds.
pub fn time_new(speed : Double, adjust_time : Bool, now : Double) -> TimeManager {
  {
    adjust_time: adjust_time,
    start_time: now,
    pause_time: None,
    speed: speed,
    force: 0.003,
    wait: -1.0 / 0.0, // negative infinity
  }
}

/// Now() = (pause_time ?? real - start_time) * speed (phira `now`).
pub fn time_now(tm : TimeManager, real : Double) -> Double {
  let base = match tm.pause_time {
    Some(p) => p
    None => real
  }
  (base - tm.start_time) * tm.speed
}

/// Reset to a new clock origin.
pub fn time_reset(tm : TimeManager, now : Double) -> Unit {
  tm.start_time = now
  tm.pause_time = None
  tm.wait = -1.0 / 0.0
}

/// Pause / resume (phira `pause` / `resume`).
pub fn time_pause(tm : TimeManager, real : Double) -> Unit {
  tm.pause_time = Some(real)
}

pub fn time_resume(tm : TimeManager, real : Double) -> Unit {
  match tm.pause_time {
    Some(p) => {
      tm.start_time += real - p
      tm.pause_time = None
      tm.wait = real + 0.1
    }
    None => ()
  }
}

/// Whether paused.
pub fn time_paused(tm : TimeManager) -> Bool {
  match tm.pause_time {
    Some(_) => true
    None => false
  }
}

/// Seek to a position (phira `seek_to`).
pub fn time_seek_to(tm : TimeManager, pos : Double, real : Double) -> Unit {
  let base = match tm.pause_time {
    Some(p) => p
    None => real
  }
  tm.start_time = base - pos / tm.speed
  tm.wait = real + 0.1
}

/// Fine adjustment toward music time (phira `update`).
pub fn time_update(tm : TimeManager, music_time : Double, real : Double) -> Unit {
  if tm.adjust_time && real > tm.wait && time_paused(tm) == false {
    tm.start_time -= (music_time - time_now(tm, real)) * tm.force
  }
}
