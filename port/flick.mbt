///|
/// One-to-one port of phira's `FlickTracker` (`prpr/src/judge.rs`, GPL-3.0-only).
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.
///
/// A tracker follows one pointer id while it stays in contact. A flick is
/// recognised when the pointer, having stopped at least once, moves fast enough
/// along the direction it was already heading.

/// `FLICK_SPEED_THRESHOLD` (judge.rs).
pub const FLICK_SPEED_THRESHOLD : Double = 0.8

/// phira hard-codes `dpi = 275` inside `FlickTracker::new` (with a `TODO`), so the
/// resulting threshold is `0.8 * 275 / 386` regardless of the real device dpi.
pub const FLICK_TRACKER_DPI : Double = 275.0
pub const FLICK_TRACKER_DPI_BASE : Double = 386.0

pub fn vec2_sub(a : Vec2, b : Vec2) -> Vec2 {
  { x: a.x - b.x, y: a.y - b.y }
}

pub fn vec2_dot(a : Vec2, b : Vec2) -> Double {
  a.x * b.x + a.y * b.y
}

pub fn vec2_len(v : Vec2) -> Double {
  (v.x * v.x + v.y * v.y).sqrt()
}

pub struct FlickTracker {
  threshold : Double
  mut last_point : Vec2
  mut last_delta : Vec2?
  mut last_time : Double
  mut flicked : Bool
  mut stopped : Bool
}

/// `FlickTracker::new(_dpi, time, point)`.
pub fn flick_tracker_new(time : Double, point : Vec2) -> FlickTracker {
  {
    threshold: FLICK_SPEED_THRESHOLD * FLICK_TRACKER_DPI / FLICK_TRACKER_DPI_BASE,
    last_point: point,
    last_delta: None,
    last_time: time,
    flicked: false,
    stopped: true,
  }
}

/// `FlickTracker::push(time, position)`.
///
/// phira normalises `delta` unconditionally; a zero-length delta yields NaN there
/// and poisons the tracker forever. We keep the previous direction instead, which
/// behaves identically for any real pointer motion.
pub fn flick_tracker_push(t : FlickTracker, time : Double, position : Vec2) -> Unit {
  let delta = vec2_sub(position, t.last_point)
  t.last_point = position
  match t.last_delta {
    Some(last) => {
      let dt = time - t.last_time
      if dt > 0.0 {
        let speed = vec2_dot(delta, last) / dt
        if speed < t.threshold {
          t.stopped = true
        }
        if t.stopped && !(t.flicked) {
          t.flicked = vec2_len(delta) / dt >= t.threshold * 2.0
        }
      }
    }
    None => ()
  }
  let len = vec2_len(delta)
  if len > 0.0 {
    t.last_delta = Some({ x: delta.x / len, y: delta.y / len })
  }
  t.last_time = time
}

pub fn flick_tracker_flicked(t : FlickTracker) -> Bool {
  t.flicked
}

/// `tracker.flicked = false` after a flick consumed the note.
pub fn flick_tracker_consume(t : FlickTracker) -> Unit {
  t.flicked = false
}
