///|
/// Tests for the touch / multi-pointer path of `port/session.mbt`, taken from
/// phira `Judge::update` (clicks & flicks block) and `FlickTracker::push`.
///
/// Coordinates: the fixture line sits at the origin with no rotation, so a
/// pointer at NDC `(x, y)` maps to line-local `(x, -y)`; every note in the base
/// fixture is at `trans_x = 0`.
///
/// NOTE: `Chart.lines[i].notes` is in *render* order (`line_sort_notes` pushes
/// holds last, exactly like phira's `JudgeLineCache::new`), so every assertion
/// below resolves the note index by its hit time instead of assuming the order.

/// Base fixture: click 1.0s, click 2.0s, hold 3.0..4.0s, drag 5.0s, flick 6.0s.
fn touch_chart() -> @port.Chart {
  match @port.parse_rpe(sess_fixture()) {
    Ok(c) => c
    Err(e) => {
      println("parse failed: \{e}")
      panic()
    }
  }
}

fn touch_session() -> @port.Session {
  @port.session_new(touch_chart())
}

/// Render-order index of the note whose hit time is `sec`.
fn idx_at(c : @port.Chart, sec : Double) -> Int {
  let ns = c.lines[0].notes
  let mut i = 0
  while i < ns.length() {
    if ns[i].time == sec {
      return i
    }
    i = i + 1
  }
  -1
}

/// Two simultaneous clicks at 2.0s, at line x = -0.5 and +0.5
/// (RPE `positionX` is scaled by 2/1350, so 675 maps to 1.0).
fn duo_fixture() -> String {
  let notes = [
    "{\"type\":1,\"above\":1,\"startTime\":[4,0,4],\"endTime\":[4,0,4],\"positionX\":-337.5,\"yOffset\":0,\"alpha\":255,\"size\":1,\"speed\":1,\"isFake\":0,\"visibleTime\":1000,\"judgeArea\":1}",
    "{\"type\":1,\"above\":1,\"startTime\":[4,0,4],\"endTime\":[4,0,4],\"positionX\":337.5,\"yOffset\":0,\"alpha\":255,\"size\":1,\"speed\":1,\"isFake\":0,\"visibleTime\":1000,\"judgeArea\":1}",
  ]
  let layer = "{\"alphaEvents\":[{\"start\":255,\"end\":255,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"moveXEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"moveYEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}],\"rotateEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[16,0,1],\"easingType\":1}]}"
  "{\"formatVersion\":3,\"offset\":0,\"bpmList\":[{\"bpm\":120,\"startTime\":[0,0,1]}],\"judgeLineList\":[{\"Name\":\"line\",\"Texture\":\"line.png\",\"eventLayers\":[\{layer}],\"notes\":[\{notes.join(",")}],\"isCover\":0,\"zOrder\":0}]}"
}

fn duo_session() -> @port.Session {
  match @port.parse_rpe(duo_fixture()) {
    Ok(c) => @port.session_new(c)
    Err(e) => {
      println("parse failed: \{e}")
      panic()
    }
  }
}

fn grade_of(s : @port.Session, note : Int) -> Int {
  let mut g = -2
  for e in @port.session_take_events(s) {
    if e.note == note {
      g = e.grade
    }
  }
  g
}

test "touch: pointer on the note is Perfect" {
  let s = touch_session()
  @port.session_update(s, 1.0)
  @port.session_touch_down(s, 0, 0.0, 0.0, 1.0)
  assert_eq(grade_of(s, idx_at(touch_chart(), 1.0)), 0)
  assert_eq(@port.session_combo(s), 1)
}

test "touch: pointer past X_DIFF_MAX does not judge" {
  let s = touch_session()
  @port.session_update(s, 1.0)
  // |0 - 0.9| / judge_area = 0.9 > X_DIFF_MAX (0.23625)
  @port.session_touch_down(s, 0, 0.9, 0.0, 1.0)
  assert_eq(@port.session_take_events(s).length(), 0)
}

test "touch: horizontal tolerance is 0.23625 in line space" {
  // 0.2 is inside, 0.24 is outside
  let inside = touch_session()
  @port.session_update(inside, 1.0)
  @port.session_touch_down(inside, 0, 0.2, 0.0, 1.0)
  assert_eq(grade_of(inside, idx_at(touch_chart(), 1.0)), 0)

  let outside = touch_session()
  @port.session_update(outside, 1.0)
  @port.session_touch_down(outside, 0, 0.24, 0.0, 1.0)
  assert_eq(@port.session_take_events(outside).length(), 0)
}

test "touch: hold starts from a pointer with the -1 code" {
  let s = touch_session()
  @port.session_update(s, 3.0)
  @port.session_touch_down(s, 0, 0.0, 0.0, 3.0)
  assert_eq(grade_of(s, idx_at(touch_chart(), 3.0)), -1)
}

test "touch: hold kept under the pointer is Perfect at its tail" {
  let s = touch_session()
  @port.session_update(s, 3.0)
  @port.session_touch_down(s, 0, 0.0, 0.0, 3.0)
  let _ = @port.session_take_events(s)
  run_until(s, 3.01, 4.02)
  // the skipped clicks auto-miss; only the hold's own grade matters here
  assert_eq(grade_of(s, idx_at(touch_chart(), 3.0)), 0)
}

test "touch: hold dropped early misses after UP_TOLERANCE" {
  let s = touch_session()
  @port.session_update(s, 3.0)
  @port.session_touch_down(s, 0, 0.0, 0.0, 3.0)
  let _ = @port.session_take_events(s)
  @port.session_update(s, 3.1)
  @port.session_touch_up(s, 0)
  @port.session_update(s, 3.2) // records up_time
  @port.session_update(s, 3.25) // still inside UP_TOLERANCE (0.05)
  assert_eq(grade_of(s, idx_at(touch_chart(), 3.0)), -2)
  @port.session_update(s, 3.3)
  assert_eq(grade_of(s, idx_at(touch_chart(), 3.0)), 3)
}

test "touch: drag auto-perfects while a pointer rests on it" {
  let s = touch_session()
  @port.session_update(s, 2.5)
  @port.session_touch_down(s, 0, 0.0, 0.0, 2.5)
  let _ = @port.session_take_events(s)
  run_until(s, 2.55, 5.05)
  assert_eq(grade_of(s, idx_at(touch_chart(), 5.0)), 0)
}

test "touch: a flick swipe judges the flick note" {
  let s = touch_session()
  @port.session_update(s, 5.8)
  let _ = @port.session_take_events(s)
  // rest far right, then swipe across the note in two fast moves
  @port.session_touch_down(s, 0, 0.8, 0.0, 5.8)
  @port.session_touch_move(s, 0, 0.5, 0.0, 5.85)
  @port.session_touch_move(s, 0, 0.1, 0.0, 5.9)
  // the swipe marks it PreJudge; it commits when its time arrives
  @port.session_update(s, 6.0)
  assert_eq(grade_of(s, idx_at(touch_chart(), 6.0)), 0)
}

test "touch: a slow drag across the note never fires a flick" {
  let s = touch_session()
  @port.session_update(s, 5.6)
  let _ = @port.session_take_events(s)
  @port.session_touch_down(s, 0, 0.8, 0.0, 5.6)
  // 0.1 NDC per 100 ms = 1 unit/s, below 2 x threshold (1.1399)
  @port.session_touch_move(s, 0, 0.7, 0.0, 5.7)
  @port.session_touch_move(s, 0, 0.6, 0.0, 5.8)
  @port.session_touch_move(s, 0, 0.5, 0.0, 5.9)
  assert_eq(@port.session_take_events(s).length(), 0)
}

test "touch: two pointers judge two notes at once" {
  let s = duo_session()
  assert_eq(@port.session_total(s), 2)
  @port.session_update(s, 2.0)
  @port.session_touch_down(s, 1, -0.5, 0.0, 2.0)
  @port.session_touch_down(s, 2, 0.5, 0.0, 2.0)
  assert_eq(@port.session_count(s, 0), 2)
  assert_eq(@port.session_combo(s), 2)
  assert_eq(@port.session_touch_count(s), 2)
}

test "touch: pointer up drops the tracker" {
  let s = duo_session()
  @port.session_update(s, 2.0)
  @port.session_touch_down(s, 1, -0.5, 0.0, 2.0)
  assert_eq(@port.session_touch_count(s), 1)
  @port.session_touch_up(s, 1)
  assert_eq(@port.session_touch_count(s), 0)
}

test "touch: speed divides the judgement offset" {
  // 2x speed: 0.2 s of music time is 0.1 s of hit offset
  let s = touch_session()
  @port.session_set_speed(s, 2.0)
  @port.session_update(s, 1.2)
  @port.session_touch_down(s, 0, 0.0, 0.0, 1.2)
  assert_eq(grade_of(s, idx_at(touch_chart(), 1.0)), 0)
}
