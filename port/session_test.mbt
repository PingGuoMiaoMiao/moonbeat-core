///|
/// Tests for the judgement loop port (`port/session.mbt`). Every expectation is
/// taken from phira's `Judge::update`: keyboard window (click LIMIT_BAD, hold
/// LIMIT_GOOD), hold release tolerance, drag/flick pre-judgement and the
/// auto-miss boundary.

/// One line, 120 BPM (1 beat = 0.5s):
///   click @ beat 2  = 1.0s
///   click @ beat 4  = 2.0s
///   hold  @ beat 6..8 = 3.0s..4.0s
///   drag  @ beat 10 = 5.0s
///   flick @ beat 12 = 6.0s
fn sess_note(ty : Int, beat : Int, end_beat : Int) -> String {
  "{\"type\":\{ty},\"above\":1,\"startTime\":[\{beat},0,4],\"endTime\":[\{end_beat},0,4],\"positionX\":0,\"yOffset\":0,\"alpha\":255,\"size\":1,\"speed\":1,\"isFake\":0,\"visibleTime\":1000,\"judgeArea\":1}"
}

fn sess_fixture() -> String {
  let notes = [
    sess_note(1, 2, 2),
    sess_note(1, 4, 4),
    sess_note(2, 6, 8),
    sess_note(4, 10, 10),
    sess_note(3, 12, 12),
  ]
  let layer = "{\"alphaEvents\":[{\"start\":255,\"end\":255,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"moveXEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"moveYEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"rotateEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}]}"
  "{\"formatVersion\":3,\"offset\":0,\"bpmList\":[{\"bpm\":120,\"startTime\":[0,0,1]}],\"judgeLineList\":[{\"Name\":\"line\",\"Texture\":\"line.png\",\"eventLayers\":[\{layer}],\"notes\":[\{notes.join(",")}],\"isCover\":0,\"zOrder\":0}]}"
}

fn sess_chart() -> @port.Chart {
  match @port.parse_rpe(sess_fixture()) {
    Ok(c) => c
    Err(e) => {
      println("parse failed: \{e}")
      panic()
    }
  }
}

fn fresh_session() -> @port.Session {
  @port.session_new(sess_chart())
}

/// Advance a session in small steps (what the frame loop does).
fn run_until(s : @port.Session, from : Double, to : Double) -> Unit {
  let mut t = from
  while t <= to {
    @port.session_update(s, t)
    t = t + 0.01
  }
}

test "session: keyboard press on time is Perfect" {
  let s = fresh_session()
  assert_eq(@port.session_total(s), 5)
  @port.session_update(s, 1.0)
  @port.session_key_down(s, 1.0)
  let ev = @port.session_take_events(s)
  assert_eq(ev.length(), 1)
  assert_eq(ev[0].grade, 0)
  assert_eq(@port.session_combo(s), 1)
  assert_eq(@port.session_count(s, 0), 1)
  // accuracy = (perfect + 0.65*good) / total = 1/5
  assert_true(close_r(@port.session_accuracy(s), 0.2))
  // score = round((0.9*0.2 + 0.1*(1/5)) * 1e6)
  assert_eq(@port.session_score(s), 200000)
}

test "session: keyboard window uses LIMIT_BAD for clicks" {
  let s = fresh_session()
  // 0.24s late: outside LIMIT_BAD (0.22) -> the press is ignored
  @port.session_key_down(s, 1.24)
  assert_eq(@port.session_take_events(s).length(), 0)
  assert_eq(@port.session_combo(s), 0)
}

test "session: auto miss once past LIMIT_BAD" {
  let s = fresh_session()
  @port.session_update(s, 1.21)
  assert_eq(@port.session_count(s, 3), 0)
  @port.session_update(s, 1.23)
  assert_eq(@port.session_count(s, 3), 1)
  assert_eq(@port.session_combo(s), 0)
}

test "session: hold released early misses after UP_TOLERANCE" {
  let s = fresh_session()
  @port.session_update(s, 3.0)
  // the two earlier clicks are auto-missed on the way here
  assert_eq(@port.session_take_events(s).length(), 2)
  @port.session_key_down(s, 3.0)
  let start = @port.session_take_events(s)
  assert_eq(start.length(), 1)
  assert_eq(start[0].grade, -1) // hold started, no grade yet
  @port.session_key_up(s)
  @port.session_update(s, 3.02) // records the release time
  @port.session_update(s, 3.04) // still inside UP_TOLERANCE (0.05)
  assert_eq(@port.session_count(s, 3), 2) // the two clicks only
  @port.session_update(s, 3.08) // past it -> Miss
  assert_eq(@port.session_count(s, 3), 3)
}

test "session: hold kept down is Perfect at its tail" {
  let s = fresh_session()
  @port.session_update(s, 3.0)
  let _ = @port.session_take_events(s)
  @port.session_key_down(s, 3.0)
  assert_eq(@port.session_take_events(s)[0].grade, -1)
  run_until(s, 3.01, 4.02)
  // tail committed as Perfect with the start offset as diff
  assert_eq(@port.session_count(s, 0), 1)
  assert_eq(@port.session_count(s, 3), 2)
}

test "session: drag auto-perfects while a key is held" {
  let s = fresh_session()
  @port.session_key_down(s, 4.90) // arms the input, judges nothing
  @port.session_update(s, 4.95)
  @port.session_update(s, 5.0)
  assert_eq(@port.session_count(s, 0), 1) // the drag
  let ev = @port.session_take_events(s)
  let mut perfect_x = 0.0
  for e in ev {
    if e.grade == 0 {
      perfect_x = e.x
    }
  }
  assert_true(close_r(perfect_x, 0.0)) // judged at its own x
}

test "session: flick auto-perfects while a key is held" {
  let s = fresh_session()
  @port.session_key_down(s, 5.90)
  @port.session_update(s, 5.95)
  @port.session_update(s, 6.0)
  assert_eq(@port.session_count(s, 0), 1) // the flick
  assert_eq(@port.session_count(s, 3), 4) // 2 clicks + hold + drag
}

test "session: drag without input still misses" {
  let s = fresh_session()
  run_until(s, 0.0, 5.30)
  // click@1.0, click@2.0, hold@3.0, drag@5.0 all missed, flick@6.0 not yet
  assert_eq(@port.session_count(s, 3), 4)
  assert_eq(@port.session_count(s, 0), 0)
}

test "session: a judged note disappears from the render frame" {
  let c = sess_chart()
  let s = @port.session_new(c)
  @port.chart_update(c, 1.0)
  let before = @port.chart_frame(c, 1.0, 0.5625, 1.0, 0.13, true)
  @port.session_key_down(s, 1.0)
  @port.chart_update(c, 1.0)
  let after = @port.chart_frame(c, 1.0, 0.5625, 1.0, 0.13, true)
  assert_true(before.notes.length() > 0)
  assert_eq(after.notes.length() + 1, before.notes.length())
}

test "session: reset clears judgements and cursors" {
  let s = fresh_session()
  @port.session_update(s, 1.0)
  @port.session_key_down(s, 1.0)
  assert_eq(@port.session_combo(s), 1)
  @port.session_reset(s)
  assert_eq(@port.session_combo(s), 0)
  assert_eq(@port.session_count(s, 0), 0)
  assert_eq(@port.session_key_count(s), 0)
  // a note can be judged again after a reset
  @port.session_update(s, 1.0)
  @port.session_key_down(s, 1.0)
  assert_eq(@port.session_combo(s), 1)
}

/// Count hold sparks between `from` and `to` while a key stays down.
fn count_sparks(s : @port.Session, from : Double, to : Double) -> Int {
  let mut sparks = 0
  let mut t = from
  while t < to {
    @port.session_update(s, t)
    for e in @port.session_take_events(s) {
      if e.grade == @port.GRADE_HOLD_PARTICLE {
        sparks = sparks + 1
      }
    }
    t = t + 0.01
  }
  sparks
}

test "session: hold emits a spark every 0.15s while held" {
  let s = fresh_session()
  // hold runs 3.0s..4.0s (beats 6..8 at 120 BPM)
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  // 3.0..3.9 held = 0.9s / 0.15s = 6 slots, the first lands one frame late
  let sparks = count_sparks(s, 3.0, 3.9)
  assert_true(sparks >= 5 && sparks <= 6)
}

test "session: hold spark interval follows chart speed" {
  let s = fresh_session()
  @port.session_set_speed(s, 2.0)
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  // interval halves to 0.075s, so the same 0.9s window yields ~12
  let sparks = count_sparks(s, 3.0, 3.9)
  assert_true(sparks >= 10 && sparks <= 12)
}

test "session: hold sparks carry no grade and never commit" {
  let s = fresh_session()
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  let mut sparks = 0
  let mut t = 3.0
  while t < 3.9 {
    @port.session_update(s, t)
    for e in @port.session_take_events(s) {
      if e.grade == @port.GRADE_HOLD_PARTICLE {
        sparks = sparks + 1
      }
    }
    t = t + 0.01
  }
  assert_true(sparks > 0)
  // only the click at 1.0s and 2.0s were committed so far; the hold is still live
  assert_eq(@port.session_combo(s), 0)
  assert_eq(@port.session_count(s, 0), 0)
  // releasing the tail still grades exactly once
  @port.session_update(s, 4.0)
  @port.session_key_up(s)
  @port.session_update(s, 4.01)
  assert_eq(@port.session_combo(s), 1)
  assert_eq(@port.session_count(s, 0), 1)
}

test "session: a spark cursor does not leak into the hit offset" {
  let s = fresh_session()
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  let _ = count_sparks(s, 3.0, 3.9)
  @port.session_update(s, 4.0)
  @port.session_key_up(s)
  @port.session_update(s, 4.01)
  // the hold started exactly on time, so the commit offset must stay ~0 even
  // though the spark cursor has advanced well past it
  assert_eq(@port.session_count(s, 0), 1)
  assert_eq(@port.session_count(s, 1), 0)
}

test "session: reset clears the spark cursor" {
  let s = fresh_session()
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  let first = count_sparks(s, 3.0, 3.9)
  assert_true(first > 0)
  @port.session_reset(s)
  @port.session_update(s, 3.0)
  @port.session_key_down(s, 3.0)
  let second = count_sparks(s, 3.0, 3.9)
  assert_eq(first, second)
}
