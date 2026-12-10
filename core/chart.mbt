///|
/// Chart data model.
/// Mirrors phira's `prpr/src/core` layer conceptually, but implemented independently in MoonBit.

/// Note categories supported by this library's v1 subset.
pub(all) enum NoteKind {
  Tap
  Hold(Double)
  Flick
}

/// A single note. `time` is in seconds (already converted + offset applied).
pub(all) struct Note {
  time : Double
  position_x : Double
  kind : NoteKind
}

/// A judgement line. Notes on it share the same BPM.
pub(all) struct JudgeLine {
  bpm : Double
  notes : Array[Note]
}

/// A parsed chart. `offset` is in seconds.
pub(all) struct Chart {
  offset : Double
  lines : Array[JudgeLine]
}

pub fn chart_placeholder() -> Bool {
  true
}
