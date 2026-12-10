///|
/// Judgment state machine.
/// Design windows and score weighting are adapted from phira (design only, no code copied).

/// The four judgment grades.
pub(all) enum Judgement {
  Perfect
  Good
  Bad
  Miss
}

/// Immutable snapshot of play statistics.
pub(all) struct JudgeState {
  combo : Int
  max_combo : Int
  perfect : Int
  good : Int
  bad : Int
  miss : Int
}

/// A fresh state with all counters at zero.
pub fn initial_state() -> JudgeState {
  { combo: 0, max_combo: 0, perfect: 0, good: 0, bad: 0, miss: 0 }
}

/// Classify a timing error (absolute seconds) into a judgment grade.
/// Window design reference: Perfect <= 0.08, Good <= 0.16, Bad <= 0.22, else Miss.
pub fn grade(delta_seconds : Double) -> Judgement {
  let d = if delta_seconds < 0.0 {
    -delta_seconds
  } else {
    delta_seconds
  }
  if d <= 0.08 {
    Perfect
  } else if d <= 0.16 {
    Good
  } else if d <= 0.22 {
    Bad
  } else {
    Miss
  }
}

/// Apply a judgment to a state, returning the updated state.
/// Perfect/Good/Bad keep the combo alive; Miss resets it.
pub fn apply(state : JudgeState, judgement : Judgement) -> JudgeState {
  match judgement {
    Perfect => {
      let c = state.combo + 1
      {
        combo: c,
        max_combo: if c > state.max_combo { c } else { state.max_combo },
        perfect: state.perfect + 1,
        good: state.good,
        bad: state.bad,
        miss: state.miss,
      }
    }
    Good => {
      let c = state.combo + 1
      {
        combo: c,
        max_combo: if c > state.max_combo { c } else { state.max_combo },
        perfect: state.perfect,
        good: state.good + 1,
        bad: state.bad,
        miss: state.miss,
      }
    }
    Bad => {
      // Bad counts as a hit but breaks the combo.
      {
        combo: 0,
        max_combo: state.max_combo,
        perfect: state.perfect,
        good: state.good,
        bad: state.bad + 1,
        miss: state.miss,
      }
    }
    Miss => {
      {
        combo: 0,
        max_combo: state.max_combo,
        perfect: state.perfect,
        good: state.good,
        bad: state.bad,
        miss: state.miss + 1,
      }
    }
  }
}

pub fn judge_placeholder() -> Bool {
  true
}
