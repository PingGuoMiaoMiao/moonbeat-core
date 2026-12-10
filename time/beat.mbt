///|
/// Beat/time conversion helpers.
/// In Phigros charts, one beat unit T = 1.875 / bpm seconds.

/// Convert chart ticks (in T units) to seconds for a given BPM.
pub fn beat_to_seconds(ticks : Double, bpm : Double) -> Double {
  ticks * 1.875 / bpm
}

/// Apply the chart offset (seconds) to a note time.
pub fn apply_offset(time : Double, offset : Double) -> Double {
  time + offset
}

pub fn beat_placeholder() -> Bool {
  true
}
