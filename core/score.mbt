///|
/// Scoring and statistics.
/// Weights adapted from phira's design: 0.9 * accuracy + 0.1 * max-combo ratio.

/// Accuracy in [0.0, 1.0]. Weights: Perfect=1.0, Good=0.6, Bad=0.2, Miss=0.0.
pub fn accuracy(state : JudgeState, total_notes : Int) -> Double {
  if total_notes <= 0 {
    return 0.0
  }
  let weighted =
    state.perfect.to_double() + state.good.to_double() * 0.6 + state.bad.to_double() * 0.2
  weighted / total_notes.to_double()
}

/// Final score in [0, 1_000_000].
pub fn score(state : JudgeState, total_notes : Int) -> Int {
  if total_notes <= 0 {
    return 0
  }
  let acc = accuracy(state, total_notes)
  let combo_ratio = state.max_combo.to_double() / total_notes.to_double()
  ((0.9 * acc + 0.1 * combo_ratio) * 1_000_000.0).to_int()
}

pub fn score_placeholder() -> Bool {
  true
}
