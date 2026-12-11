///|
/// One-to-one port of phira `prpr/src/judge.rs` (GPL-3.0-only): judgement
/// windows, JudgeInner state and scoring. The core `judge_click` / `judge_auto`
/// functions mirror phira's keyboard & auto-miss paths exactly.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// phira judgement constants.
pub const LIMIT_PERFECT : Double = 0.08
pub const LIMIT_GOOD : Double = 0.16
pub const LIMIT_BAD : Double = 0.22
pub const UP_TOLERANCE : Double = 0.05
pub const EARLY_OFFSET : Double = 0.07

/// phira `Judgement`.
pub enum Judgement {
  Perfect
  Good
  Bad
  Miss
}

/// Judgement constructors ( MoonBit enum values are read-only across packages).
pub fn judgement_perfect() -> Judgement { Perfect }
pub fn judgement_good() -> Judgement { Good }
pub fn judgement_bad() -> Judgement { Bad }
pub fn judgement_miss() -> Judgement { Miss }

/// phira `JudgeStatus`.
///
/// `Hold(perfect, at, diff, pre_judge_up, up_time)` - the exact five fields of
/// phira's variant: the grade the hold started with, when it started, the hit
/// offset recorded at start, whether the tail has reached `LIMIT_BAD`, and the
/// time the fingers left (infinite while still held).
pub enum JudgeStatus {
  NotJudged
  PreJudge
  Judged
  Hold(Bool, Double, Double, Bool, Double)
}

/// Constructors to keep variants live and usable by note/render layers.
pub fn judge_not_judged() -> JudgeStatus { NotJudged }
pub fn judge_pre() -> JudgeStatus { PreJudge }
pub fn judge_done() -> JudgeStatus { Judged }

/// Hold status with phira's defaults (`pre_judge_up = false`, still held).
pub fn judge_hold(perfect : Bool, at : Double, diff : Double) -> JudgeStatus {
  Hold(perfect, at, diff, false, 1.0 / 0.0)
}

/// Full hold status (used by the judgement loop).
pub fn judge_hold_state(perfect : Bool, at : Double, diff : Double, pre_judge_up : Bool, up_time : Double) -> JudgeStatus {
  Hold(perfect, at, diff, pre_judge_up, up_time)
}

/// phira `judge_click`: keyboard judgement for a click note (judge.rs keys_down path).
/// `dt` = |music_time - note.time| / speed. Only call when dt <= LIMIT_BAD.
pub fn judge_click(dt : Double) -> Judgement {
  if dt <= LIMIT_PERFECT { Perfect }
  else if dt <= LIMIT_GOOD { Good }
  else { Bad }
}

/// Touch-path early offset (phira: dt<0 => (dt + EARLY_OFFSET).min(0).abs()).
pub fn judge_dt_touch(dt : Double) -> Double {
  if dt < 0.0 {
    let v = dt + EARLY_OFFSET
    if v < 0.0 { -v } else { 0.0 }
  } else {
    dt
  }
}

/// Whether a click tap at `dt` is within the acceptable window (LIMIT_BAD).
pub fn click_in_window(dt : Double) -> Bool { dt <= LIMIT_BAD }

/// Whether a hold tap at `dt` starts the hold (LIMIT_GOOD).
pub fn hold_in_window(dt : Double) -> Bool { dt <= LIMIT_GOOD }

/// phira `judge_auto`: auto miss when the note passes LIMIT_BAD.
/// Returns Some(Miss) if `dt` (music_time-note.time)/speed > LIMIT_BAD.
pub fn judge_auto(dt : Double) -> Judgement? {
  if dt > LIMIT_BAD { Some(Miss) } else { None }
}

/// phira `JudgeInner`: counters, combo and diffs.
pub struct JudgeInner {
  mut combo : Int
  mut max_combo : Int
  counts : Array[Int] // [perfect, good, bad, miss]
  mut good_diffs : Array[Double]
  total : Int
}

pub fn judge_new(total : Int) -> JudgeInner {
  { combo: 0, max_combo: 0, counts: [0, 0, 0, 0], good_diffs: [], total: total }
}

fn idx(j : Judgement) -> Int {
  match j {
    Perfect => 0
    Good => 1
    Bad => 2
    Miss => 3
  }
}

/// phira `commit`: update counters/combo. `diff`<0 = early, >0 = late.
pub fn judge_commit(ji : JudgeInner, j : Judgement, diff : Double) -> Unit {
  let _early = diff < 0.0
  match j {
    Good => ji.good_diffs.push(diff)
    _ => ()
  }
  let i = idx(j)
  ji.counts[i] += 1
  match j {
    Perfect => incr_combo(ji)
    Good => incr_combo(ji)
    _ => ji.combo = 0
  }
}

fn incr_combo(ji : JudgeInner) -> Unit {
  ji.combo += 1
  if ji.combo > ji.max_combo { ji.max_combo = ji.combo }
}

/// phira `accuracy` = (perfect + 0.65*good) / total.
pub fn judge_accuracy(ji : JudgeInner) -> Double {
  if ji.total == 0 { return 0.0 }
  let v = ji.counts[0].to_double() + ji.counts[1].to_double() * 0.65
  v / ji.total.to_double()
}

/// phira `real_time_accuracy`: denominator = judged count.
pub fn judge_real_time_accuracy(ji : JudgeInner) -> Double {
  let cnt = ji.counts[0] + ji.counts[1] + ji.counts[2] + ji.counts[3]
  if cnt == 0 { return 1.0 }
  let v = ji.counts[0].to_double() + ji.counts[1].to_double() * 0.65
  v / cnt.to_double()
}

/// phira `score`: all-perfect shortcut; else round((0.9*acc + 0.1*comboRatio)*1e6).
pub fn judge_score(ji : JudgeInner) -> Int {
  let total = ji.total
  if total == 0 { return 0 }
  if ji.counts[0] == total { return 1000000 }
  let acc = judge_accuracy(ji)
  let combo_ratio = ji.max_combo.to_double() / total.to_double()
  let score = (0.9 * acc + 0.1 * combo_ratio) * 1000000.0
  // phira uses f64::round (half away from zero); values here are non-negative
  (score + 0.5).to_int()
}

pub fn judge_combo(ji : JudgeInner) -> Int { ji.combo }
pub fn judge_max_combo(ji : JudgeInner) -> Int { ji.max_combo }
pub fn judge_count(ji : JudgeInner, j : Judgement) -> Int { ji.counts[idx(j)] }

/// Reset counters (phira `reset`).
pub fn judge_reset(ji : JudgeInner) -> Unit {
  ji.combo = 0
  ji.max_combo = 0
  ji.counts[0] = 0
  ji.counts[1] = 0
  ji.counts[2] = 0
  ji.counts[3] = 0
  ji.good_diffs = []
}
