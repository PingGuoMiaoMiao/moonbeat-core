///|
/// One-to-one port of phira `prpr/src/judge.rs` judgement loop (GPL-3.0-only):
/// key cursor, hold pre-judge/release, auto-miss, drag & flick pre-judgement,
/// touch / multi-pointer path with `FlickTracker`, commit offsets and commit
/// order transcribed line by line.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// `NOTE_WIDTH_RATIO_BASE` (`prpr/src/core.rs`): the note half-width at scale 1.
pub const NOTE_WIDTH_RATIO_BASE : Double = 0.13175016

/// `X_DIFF_MAX` (`judge.rs::update`): `0.21 / (16 / 9) * 2`.
const X_DIFF_MAX : Double = 0.23625

/// Distance weight when ranking candidates (`DIST_FACTOR`).
const DIST_FACTOR : Double = 0.2

/// Judgement codes, matching phira's `Judgement` as `u8`.
pub const GRADE_PERFECT : Int = 0
pub const GRADE_GOOD : Int = 1
pub const GRADE_BAD : Int = 2
pub const GRADE_MISS : Int = 3
/// phira records a hold start as `Err(perfect)` instead of a grade; the final
/// grade arrives when the tail is released, so the host gets a separate code.
pub const GRADE_HOLD_START : Int = -1

/// Host-only code: a hold spark. Carries no grade, commits nothing; it exists
/// so the renderer can place the spark at the note instead of the line origin.
pub const GRADE_HOLD_PARTICLE : Int = -2

/// One entry of phira's `judgements` vector, in the order the core produced it.
pub struct JudgeEvent {
  /// 0 perfect, 1 good, 2 bad, 3 miss, -1 hold started
  grade : Int
  line : Int
  note : Int
  /// note x in line-local units at the moment of judgement (for hit FX)
  x : Double
  /// raw offset `judged_time - note.time` (before the drag/flick zeroing)
  diff : Double
}

/// One live pointer: phira's `Judge::trackers` entry plus the pointer's last
/// normalised device position (needed by hold / drag / flick pre-judgement).
pub struct Ptr {
  id : Int
  mut x : Double
  mut y : Double
  mut tracker : FlickTracker
}

/// phira `Judge`: chart + counters + per-line note cursors + input state.
pub struct Session {
  chart : Chart
  inner : JudgeInner
  /// per line: indices of the non-fake notes, ordered by time
  orders : Array[Array[Int]]
  /// per line: how many entries of `orders` are already past (`Judge::notes[i].1`)
  cursors : Array[Int]
  /// per line, per note: music time of the next hold spark. `-1` = not started.
  /// phira keeps this in the `at` field of `JudgeStatus::Hold`; we keep it out
  /// of the judge state so the hit offset stays intact.
  hold_particles : Array[Array[Double]]
  mut last_time : Double
  /// number of keys currently held (`key_down_count`)
  mut key_count : Int
  mut events : Array[JudgeEvent]
  /// `res.config.speed`: scales note travel speed and the commit offset.
  mut speed : Double
  /// screen aspect (`W / H`) used to invert each line's transform.
  mut aspect : Double
  /// live pointers
  pointers : Array[Ptr]
}

fn judgement_of_grade(g : Int) -> Judgement {
  if g == GRADE_PERFECT {
    Perfect
  } else if g == GRADE_GOOD {
    Good
  } else if g == GRADE_BAD {
    Bad
  } else {
    Miss
  }
}

fn is_judged(s : JudgeStatus) -> Bool {
  match s {
    Judged => true
    _ => false
  }
}

fn is_not_judged(s : JudgeStatus) -> Bool {
  match s {
    NotJudged => true
    _ => false
  }
}

fn is_pre_judge(s : JudgeStatus) -> Bool {
  match s {
    PreJudge => true
    _ => false
  }
}

/// `Judge::new`'s per-line index: non-fake notes sorted by time.
fn build_order(l : JudgeLine) -> Array[Int] {
  let out : Array[Int] = []
  let mut i = 0
  while i < l.notes.length() {
    if !(l.notes[i].fake) {
      out.push(i)
    }
    i = i + 1
  }
  // stable insertion sort (phira uses sort_by_key on a NaNs-last time key)
  let mut a = 1
  while a < out.length() {
    let item = out[a]
    let it = l.notes[item].time
    let mut b = a
    while b > 0 && l.notes[out[b - 1]].time > it {
      out[b] = out[b - 1]
      b = b - 1
    }
    out[b] = item
    a = a + 1
  }
  out
}

/// `Judge::new`.
pub fn session_new(c : Chart) -> Session {
  let orders : Array[Array[Int]] = []
  let cursors : Array[Int] = []
  let hold_particles : Array[Array[Double]] = []
  let mut total = 0
  for l in c.lines {
    orders.push(build_order(l))
    cursors.push(0)
    let slots : Array[Double] = []
    for _n in l.notes {
      slots.push(-1.0)
    }
    hold_particles.push(slots)
    for n in l.notes {
      if !(n.fake) {
        total = total + 1
      }
    }
  }
  {
    chart: c,
    inner: judge_new(total),
    orders: orders,
    cursors: cursors,
    hold_particles: hold_particles,
    last_time: 0.0,
    key_count: 0,
    events: [],
    speed: 1.0,
    aspect: 16.0 / 9.0,
    pointers: [],
  }
}

/// `Judge::reset` plus `chart.reset()` (clears every note's status).
pub fn session_reset(s : Session) -> Unit {
  chart_reset(s.chart)
  judge_reset(s.inner)
  let mut i = 0
  while i < s.cursors.length() {
    s.cursors[i] = 0
    i = i + 1
  }
  s.last_time = 0.0
  s.key_count = 0
  s.events = []
  s.pointers.clear()
  for slots in s.hold_particles {
    for i = 0; i < slots.length(); i = i + 1 {
      slots[i] = -1.0
    }
  }
}

/// Record a judgement exactly like phira's commit loop: miss always carries
/// `0.25`, drag / flick carry `0`, everything else the hit offset in seconds.
fn session_emit(s : Session, grade : Int, line_id : Int, note_id : Int, t : Double, raw_diff : Double) -> Unit {
  let n = s.chart.lines[line_id].notes[note_id]
  object_set_time(n.object, t)
  let x = anim_now(n.object.trans_x, 0.0)
  s.events.push({ grade: grade, line: line_id, note: note_id, x: x, diff: raw_diff })
  if grade >= 0 {
    // phira: miss always 0.25, drag / flick 0, everything else
    // `(diff.unwrap_or(t) - note.time) / spd`.
    let commit_diff = if grade == GRADE_MISS {
      0.25
    } else {
      match n.kind {
        Drag => 0.0
        Flick => 0.0
        _ => raw_diff / s.speed
      }
    }
    judge_commit(s.inner, judgement_of_grade(grade), commit_diff)
  }
}

/// phira's keyboard branch: find the earliest untouched click / hold note.
fn find_first_click_hold(s : Session) -> (Int, Int)? {
  let mut best : (Int, Int)? = None
  let mut best_time = 0.0
  let mut li = 0
  let n_lines = s.chart.lines.length()
  while li < n_lines {
    let line = s.chart.lines[li]
    let ord = s.orders[li]
    let mut i = s.cursors[li]
    let mut found = -1
    while i < ord.length() {
      let id = ord[i]
      let n = line.notes[id]
      let pick = match n.kind {
        Click => true
        Hold(_, _) => true
        _ => false
      }
      if pick && is_not_judged(note_judge(n)) {
        found = id
        break
      }
      i = i + 1
    }
    if found >= 0 {
      let nt = line.notes[found].time
      if best is None || nt < best_time {
        best = Some((li, found))
        best_time = nt
      }
    }
    li = li + 1
  }
  best
}

/// Key pressed at music time `t` (`keys_down` path of `Judge::update`).
pub fn session_key_down(s : Session, t : Double) -> Unit {
  s.key_count = s.key_count + 1
  match find_first_click_hold(s) {
    None => ()
    Some(pair) => {
      let (li, id) = pair
      let n = s.chart.lines[li].notes[id]
      let is_click = match n.kind {
        Click => true
        _ => false
      }
      let dt = if t - n.time < 0.0 {
        n.time - t
      } else {
        t - n.time
      }
      let limit = if is_click { LIMIT_BAD } else { LIMIT_GOOD }
      if dt <= limit {
        if is_click {
          let grade = if dt <= LIMIT_PERFECT {
            GRADE_PERFECT
          } else if dt <= LIMIT_GOOD {
            GRADE_GOOD
          } else {
            GRADE_BAD
          }
          note_set_judge(n, Judged)
          session_emit(s, grade, li, id, t, t - n.time)
        } else {
          note_set_judge(n, judge_hold_state(dt <= LIMIT_PERFECT, t, t, false, 1.0 / 0.0))
          session_emit(s, GRADE_HOLD_START, li, id, t, t - n.time)
        }
      }
    }
  }
}

/// Key released (`key_down_count` follows the host's held-key count).
pub fn session_key_up(s : Session) -> Unit {
  if s.key_count > 0 {
    s.key_count = s.key_count - 1
  }
}

/// `res.config.speed` — multiplies note travel and divides the commit offset.
pub fn session_set_speed(s : Session, speed : Double) -> Unit {
  s.speed = if speed > 0.0 { speed } else { 1.0 }
}

pub fn session_speed(s : Session) -> Double {
  s.speed
}

/// Screen aspect (`W / H`); touch points are mapped back through each line's
/// inverse transform with this value.
pub fn session_set_aspect(s : Session, aspect : Double) -> Unit {
  s.aspect = if aspect > 0.0 { aspect } else { 16.0 / 9.0 }
}

/// `f.classify()` being Zero / Subnormal / Normal, i.e. "usable coordinate".
fn finite(v : Double) -> Bool {
  // NaN and ±inf both turn the product into NaN.
  v * 0.0 == 0.0
}

fn pointer_index(s : Session, id : Int) -> Int {
  let mut i = 0
  while i < s.pointers.length() {
    if s.pointers[i].id == id {
      return i
    }
    i = i + 1
  }
  -1
}

fn pointer_set(s : Session, id : Int, x : Double, y : Double, tr : FlickTracker) -> Unit {
  let i = pointer_index(s, id)
  if i >= 0 {
    let p = s.pointers[i]
    p.x = x
    p.y = y
    p.tracker = tr
  } else {
    s.pointers.push({ id: id, x: x, y: y, tracker: tr })
  }
}

fn pointer_get(s : Session, id : Int) -> Ptr? {
  let i = pointer_index(s, id)
  if i >= 0 {
    Some(s.pointers[i])
  } else {
    None
  }
}

fn pointer_remove(s : Session, id : Int) -> Unit {
  let i = pointer_index(s, id)
  if i >= 0 {
    let _ = s.pointers.remove(i)
  }
}

/// `inv.transform_point(Point::new(p.x, -p.y))` for one line.
fn touch_local(line : JudgeLine, lines : Array[JudgeLine], aspect : Double, tx : Double, ty : Double) -> Vec2? {
  match mat_inverse(line_now_transform(line, lines, aspect)) {
    None => None
    Some(inv) => {
      let p = mat_apply(inv, vec2(tx, -ty))
      if finite(p.x) && finite(p.y) {
        Some(p)
      } else {
        None
      }
    }
  }
}

/// `pos[line][pointer]`: every pointer mapped into each line's local frame.
fn pointer_positions(s : Session) -> Array[Array[Vec2?]] {
  let out : Array[Array[Vec2?]] = []
  for line in s.chart.lines {
    let row : Array[Vec2?] = []
    for p in s.pointers {
      row.push(touch_local(line, s.chart.lines, s.aspect, p.x, p.y))
    }
    out.push(row)
  }
  out
}

/// `pos.iter().any(|p| (p.x - x).abs() / judge_area <= X_DIFF_MAX)`.
fn pointer_on(pos : Array[Array[Vec2?]], li : Int, x : Double, area : Double) -> Bool {
  if li >= pos.length() {
    return false
  }
  let row = pos[li]
  let mut i = 0
  while i < row.length() {
    match row[i] {
      Some(p) => {
        let d = p.x - x
        let dx = if d < 0.0 { -d } else { d }
        if dx / area <= X_DIFF_MAX {
          return true
        }
      }
      None => ()
    }
    i = i + 1
  }
  false
}

/// `pos.iter().any(|p| dx <= X_DIFF_MAX && dt <= LIMIT_BAD - LIMIT_PERFECT * max(dx - 0.9, 0))`.
fn pointer_near(pos : Array[Array[Vec2?]], li : Int, x : Double, area : Double, dt : Double) -> Bool {
  if li >= pos.length() {
    return false
  }
  let row = pos[li]
  let mut i = 0
  while i < row.length() {
    match row[i] {
      Some(p) => {
        let d = p.x - x
        let dx = (if d < 0.0 { -d } else { d }) / area
        if dx <= X_DIFF_MAX {
          let limit = LIMIT_BAD - LIMIT_PERFECT * (if dx > 0.9 { dx - 0.9 } else { 0.0 })
          if dt <= limit {
            return true
          }
        }
      }
      None => ()
    }
    i = i + 1
  }
  false
}

/// phira's `clicks & flicks` block: pick the best candidate by
/// `dt + max(dist / NOTE_WIDTH_RATIO_BASE - 1, 0) * DIST_FACTOR` and judge it.
fn touch_judge(s : Session, id : Int, tx : Double, ty : Double, t : Double, click : Bool) -> Unit {
  let n_lines = s.chart.lines.length()
  let spd = s.speed
  let mut best_line = -1
  let mut best_note = -1
  let mut best_dt = 0.0
  let mut best_key = LIMIT_BAD + (X_DIFF_MAX / NOTE_WIDTH_RATIO_BASE - 1.0) * DIST_FACTOR
  let mut li = 0
  while li < n_lines {
    let line = s.chart.lines[li]
    line_set_time(line, t)
    match touch_local(line, s.chart.lines, s.aspect, tx, ty) {
      None => ()
      Some(pos) => {
        let ord = s.orders[li]
        let mut i = s.cursors[li]
        while i < ord.length() {
          let ni = ord[i]
          let n = line.notes[ni]
          let st = note_judge(n)
          let relevant = match st {
            NotJudged => true
            PreJudge => true
            _ => false
          }
          if relevant {
            let is_click_note = match n.kind {
              Click => true
              _ => false
            }
            let is_hold_note = match n.kind {
              Hold(_, _) => true
              _ => false
            }
            let is_flick_note = match n.kind {
              Flick => true
              _ => false
            }
            let is_drag_note = match n.kind {
              Drag => true
              _ => false
            }
            // a flick can never hit a click or a hold
            if click || !(is_click_note || is_hold_note) {
              let raw_dt = (n.time - t) / spd
              if raw_dt >= best_key {
                break
              }
              // early hits get the `EARLY_OFFSET` compensation
              let dt = if raw_dt < 0.0 {
                let v = raw_dt + EARLY_OFFSET
                if v > 0.0 {
                  0.0
                } else {
                  -v
                }
              } else {
                raw_dt
              }
              object_set_time(n.object, t)
              let nx = anim_now(n.object.trans_x, 0.0)
              let dx = nx - pos.x
              let dist = (if dx < 0.0 { -dx } else { dx }) / n.judge_area
              if dist <= X_DIFF_MAX {
                let dt_limit = if is_click_note {
                  LIMIT_BAD - LIMIT_PERFECT * (if dist > 0.9 { dist - 0.9 } else { 0.0 })
                } else {
                  LIMIT_GOOD
                }
                if dt <= dt_limit {
                  // flick / drag notes may be struck a whole `LIMIT_GOOD` early
                  let key_dt = if is_flick_note || is_drag_note {
                    dt + LIMIT_GOOD
                  } else {
                    dt
                  }
                  let spread = dist / NOTE_WIDTH_RATIO_BASE - 1.0
                  let key = key_dt + (if spread > 0.0 { spread } else { 0.0 }) * DIST_FACTOR
                  if key < best_key {
                    best_key = key
                    best_line = li
                    best_note = ni
                    best_dt = key_dt
                  }
                }
              }
            }
          }
          i = i + 1
        }
      }
    }
    li = li + 1
  }
  if best_line < 0 {
    return
  }
  let line = s.chart.lines[best_line]
  let n = line.notes[best_note]
  let is_drag_note = match n.kind {
    Drag => true
    _ => false
  }
  if is_drag_note {
    // phira: "reject by drag" - drags are never judged from a pointer
    return
  }
  let is_hold_note = match n.kind {
    Hold(_, _) => true
    _ => false
  }
  let is_flick_note = match n.kind {
    Flick => true
    _ => false
  }
  if click {
    if is_flick_note {
      return
    }
    if best_dt <= LIMIT_GOOD || is_hold_note {
      if is_hold_note {
        note_set_judge(n, judge_hold_state(best_dt <= LIMIT_PERFECT, t, t, false, 1.0 / 0.0))
        session_emit(s, GRADE_HOLD_START, best_line, best_note, t, t - n.time)
      } else {
        note_set_judge(n, Judged)
        let grade = if best_dt <= LIMIT_PERFECT {
          GRADE_PERFECT
        } else {
          GRADE_GOOD
        }
        session_emit(s, grade, best_line, best_note, t, t - n.time)
      }
    } else if is_not_judged(note_judge(n)) {
      // keep the note alive so it can still be hit, but record the Bad
      note_set_judge(n, PreJudge)
      session_emit(s, GRADE_BAD, best_line, best_note, t, t - n.time)
    }
  } else {
    // flick consumed: the note becomes PreJudge and auto-perfects when due
    note_set_judge(n, PreJudge)
    match pointer_get(s, id) {
      None => ()
      Some(p) => flick_tracker_consume(p.tracker)
    }
  }
}

/// Pointer went down (`TouchPhase::Started`). `x`/`y` are normalised device
/// coordinates (-1..1, y up), `t` is music time in seconds.
pub fn session_touch_down(s : Session, id : Int, x : Double, y : Double, t : Double) -> Unit {
  pointer_set(s, id, x, y, flick_tracker_new(t, vec2(x, y)))
  touch_judge(s, id, x, y, t, true)
}

/// Pointer moved (`TouchPhase::Moved`). Judges a flick if the tracker fired.
pub fn session_touch_move(s : Session, id : Int, x : Double, y : Double, t : Double) -> Unit {
  match pointer_get(s, id) {
    None => ()
    Some(p) => {
      let tr = p.tracker
      flick_tracker_push(tr, t, vec2(x, y))
      p.x = x
      p.y = y
      p.tracker = tr
      // phira re-checks `flicked` on every `Moved` frame; `touch_judge` clears
      // the flag once a note consumes it.
      if flick_tracker_flicked(tr) {
        touch_judge(s, id, x, y, t, false)
      }
    }
  }
}

/// Pointer released (`TouchPhase::Ended` / `Cancelled`); drops the tracker.
pub fn session_touch_up(s : Session, id : Int) -> Unit {
  pointer_remove(s, id)
}

/// How many pointers are currently tracked.
pub fn session_touch_count(s : Session) -> Int {
  s.pointers.length()
}

/// `Judge::update`; call once per frame with music time.
pub fn session_update(s : Session, t : Double) -> Unit {
  let n_lines = s.chart.lines.length()
  let spd = s.speed
  // phira sets every line's time before mapping pointers into line space
  let mut l0 = 0
  while l0 < n_lines {
    line_set_time(s.chart.lines[l0], t)
    l0 = l0 + 1
  }
  let pos = pointer_positions(s)
  // ---- hold continuation, auto miss, drag / flick pre-judgement ----------
  let mut li = 0
  while li < n_lines {
    let line = s.chart.lines[li]
    let ord = s.orders[li]
    let mut i = s.cursors[li]
    while i < ord.length() {
      let id = ord[i]
      let n = line.notes[id]
      let mut done = false
      match note_judge(n) {
        Hold(perfect, at, diff, pre_up, up_time) => {
          let et = match n.kind {
            Hold(v, _) => v
            _ => n.time
          }
          // phira `core/note.rs::update`: while the hold is live, emit one spark
          // every `HOLD_PARTICLE_INTERVAL / speed` seconds. The cursor advances
          // by the interval (not to `t`) so a frame hitch does not shift the beat.
          let cur = s.hold_particles[li][id]
          if cur < 0.0 {
            s.hold_particles[li][id] = t
          } else if t > cur {
            s.hold_particles[li][id] = cur + HOLD_PARTICLE_INTERVAL / spd
            session_emit(s, GRADE_HOLD_PARTICLE, li, id, t, 0.0)
          }
          if (et - t) / spd <= LIMIT_BAD {
            note_set_judge(n, judge_hold_state(perfect, at, diff, true, up_time))
            done = true
          } else {
            // a hold is "held" while a key is down *or* a pointer still sits on it
            let nx = anim_now(n.object.trans_x, 0.0)
            let holding = s.key_count != 0 || pointer_on(pos, li, nx, n.judge_area)
            if !(holding) {
              if t > up_time + UP_TOLERANCE {
                note_set_judge(n, Judged)
                session_emit(s, GRADE_MISS, li, id, t, 0.25)
              } else if up_time > 1.0e9 {
                note_set_judge(n, judge_hold_state(perfect, at, diff, pre_up, t))
              }
            } else {
              note_set_judge(n, judge_hold_state(perfect, at, diff, pre_up, 1.0 / 0.0))
            }
            done = true
          }
        }
        _ => ()
      }
      if !(done) && is_not_judged(note_judge(n)) {
        let dt = (t - n.time) / spd
        if dt > LIMIT_BAD {
          // process miss
          note_set_judge(n, Judged)
          session_emit(s, GRADE_MISS, li, id, t, 0.25)
        } else if -dt > LIMIT_BAD {
          break
        } else {
          let is_drag = match n.kind {
            Drag => true
            _ => false
          }
          let is_flick = match n.kind {
            Flick => true
            _ => false
          }
          // clicks wait for a real press; drag needs an input, flick needs a key
          if !(is_drag) && (s.key_count == 0 || !(is_flick)) {
            ()
          } else {
            let adt = if dt < 0.0 { -dt } else { dt }
            let nx = anim_now(n.object.trans_x, 0.0)
            if s.key_count != 0 || pointer_near(pos, li, nx, n.judge_area, adt) {
              note_set_judge(n, PreJudge)
            }
          }
        }
      }
      i = i + 1
    }
    li = li + 1
  }
  // ---- process pre-judge (hold tails, drag / flick auto-perfect) ---------
  let mut li2 = 0
  while li2 < n_lines {
    let line = s.chart.lines[li2]
    line_set_time(line, t)
    let ord = s.orders[li2]
    let mut i = s.cursors[li2]
    while i < ord.length() {
      let id = ord[i]
      let n = line.notes[id]
      let mut finished = false
      match note_judge(n) {
        Hold(perfect, _at, diff, true, _up) => {
          let et = match n.kind {
            Hold(v, _) => v
            _ => n.time
          }
          if et <= t {
            note_set_judge(n, Judged)
            session_emit(s, if perfect { GRADE_PERFECT } else { GRADE_GOOD }, li2, id, t, diff - n.time)
            finished = true
          }
        }
        _ => ()
      }
      if !(finished) {
        let is_click = match n.kind {
          Click => true
          _ => false
        }
        let ghost_t = t + LIMIT_GOOD
        let mut skip = false
        if is_click {
          if ghost_t < n.time {
            break
          }
        } else if t < n.time {
          skip = true
        }
        if !(skip) && is_pre_judge(note_judge(n)) {
          note_set_judge(n, Judged)
          if !(is_click) {
            session_emit(s, GRADE_PERFECT, li2, id, t, t - n.time)
          }
        }
      }
      i = i + 1
    }
    li2 = li2 + 1
  }
  // ---- advance past everything already judged ---------------------------
  let mut li3 = 0
  while li3 < n_lines {
    let line = s.chart.lines[li3]
    let ord = s.orders[li3]
    while s.cursors[li3] < ord.length() && is_judged(note_judge(line.notes[ord[s.cursors[li3]]])) {
      s.cursors[li3] = s.cursors[li3] + 1
    }
    li3 = li3 + 1
  }
  s.last_time = t
}

/// Judgements produced since the last call (the host drains this each frame).
pub fn session_take_events(s : Session) -> Array[JudgeEvent] {
  let out = s.events
  s.events = []
  out
}

pub fn session_score(s : Session) -> Int { judge_score(s.inner) }
pub fn session_accuracy(s : Session) -> Double { judge_accuracy(s.inner) }
pub fn session_real_time_accuracy(s : Session) -> Double { judge_real_time_accuracy(s.inner) }
pub fn session_combo(s : Session) -> Int { judge_combo(s.inner) }
pub fn session_max_combo(s : Session) -> Int { judge_max_combo(s.inner) }
pub fn session_count(s : Session, g : Int) -> Int { judge_count(s.inner, judgement_of_grade(g)) }
pub fn session_total(s : Session) -> Int { s.inner.total }
pub fn session_end_time(s : Session) -> Double { chart_end_time(s.chart) }
pub fn session_key_count(s : Session) -> Int { s.key_count }
