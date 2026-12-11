///|
/// One-to-one port of phira `prpr/src/core.rs` `Triple` + `BpmList` (GPL-3.0-only).
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// `Triple(i, n, d)` means `i + n / d` beats, exactly as in RPE charts.
pub struct Triple {
  i : Int
  n : Int
  d : Int
}

/// Construct a Triple, guarding against a zero denominator (phira defaults d = 1).
pub fn triple(i : Int, n : Int, d : Int) -> Triple {
  { i: i, n: n, d: if d == 0 { 1 } else { d } }
}

/// `Triple::beats()`
pub fn triple_beats(t : Triple) -> Double {
  t.i.to_double() + t.n.to_double() / t.d.to_double()
}

/// One BPM control point: `(beats, time_in_seconds, bpm)`.
pub struct BpmPoint {
  beats : Double
  time : Double
  bpm : Double
}

/// `BpmList` - converts between beats and absolute seconds.
pub struct BpmList {
  elements : Array[BpmPoint]
  mut cursor : Int
}

/// `BpmList::new` - `ranges` is a list of `(beats, bpm)`, already sorted by beats.
pub fn bpm_list_new(ranges : Array[(Double, Double)]) -> BpmList {
  let elements : Array[BpmPoint] = []
  let mut time = 0.0
  let mut last_beats = 0.0
  let mut has_last = false
  let mut last_bpm = 0.0
  for r in ranges {
    let now_beats = r.0
    let bpm = r.1
    if has_last {
      time = time + (now_beats - last_beats) * (60.0 / last_bpm)
    }
    last_beats = now_beats
    last_bpm = bpm
    has_last = true
    elements.push({ beats: now_beats, time: time, bpm: bpm })
  }
  if elements.length() == 0 {
    elements.push({ beats: 0.0, time: 0.0, bpm: 120.0 })
  }
  { elements: elements, cursor: 0 }
}

/// Single-BPM convenience constructor.
pub fn bpm_single(bpm : Double) -> BpmList {
  bpm_list_new([(0.0, bpm)])
}

/// `BpmList::time_beats` - seconds for a given beat position.
pub fn bpm_time_beats(b : BpmList, beats : Double) -> Double {
  let n = b.elements.length()
  while b.cursor + 1 < n && b.elements[b.cursor + 1].beats <= beats {
    b.cursor = b.cursor + 1
  }
  while b.cursor != 0 && b.elements[b.cursor].beats > beats {
    b.cursor = b.cursor - 1
  }
  let e = b.elements[b.cursor]
  e.time + (beats - e.beats) * (60.0 / e.bpm)
}

/// `BpmList::time` for a `Triple`.
pub fn bpm_time(b : BpmList, t : Triple) -> Double {
  bpm_time_beats(b, triple_beats(t))
}

/// `BpmList::beat` - beat position for a given time in seconds.
pub fn bpm_beat(b : BpmList, time : Double) -> Double {
  let n = b.elements.length()
  while b.cursor + 1 < n && b.elements[b.cursor + 1].time <= time {
    b.cursor = b.cursor + 1
  }
  while b.cursor != 0 && b.elements[b.cursor].time > time {
    b.cursor = b.cursor - 1
  }
  let e = b.elements[b.cursor]
  e.beats + (time - e.time) / (60.0 / e.bpm)
}
