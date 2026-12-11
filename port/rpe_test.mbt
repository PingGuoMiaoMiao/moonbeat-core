///|
/// Tests for the RPE parser port. Every expectation below is derived from
/// phira's own formulas (BPM time = beats * 60/bpm, note x = positionX/(RPE_WIDTH/2),
/// yOffset = yOffset * 2 / RPE_HEIGHT * speed).

fn close_r(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) < 0.0001
}

fn rpe_fixture() -> String {
  "{\"formatVersion\":3,\"offset\":0,\"bpmList\":[{\"bpm\":120,\"startTime\":[0,0,1]}],\"judgeLineList\":[{\"Name\":\"line\",\"Texture\":\"line.png\",\"eventLayers\":[{\"alphaEvents\":[{\"start\":255,\"end\":255,\"startTime\":[0,0,1],\"endTime\":[2,0,1],\"easingType\":1}],\"moveXEvents\":[{\"start\":0,\"end\":0,\"startTime\":[0,0,1],\"endTime\":[2,0,1],\"easingType\":1}],\"moveYEvents\":[{\"start\":0,\"end\":100,\"startTime\":[0,0,1],\"endTime\":[2,0,1],\"easingType\":1}],\"rotateEvents\":[{\"start\":0,\"end\":90,\"startTime\":[0,0,1],\"endTime\":[2,0,1],\"easingType\":2}]}],\"notes\":[{\"type\":1,\"above\":1,\"startTime\":[1,0,1],\"endTime\":[1,0,1],\"positionX\":675,\"yOffset\":0,\"alpha\":255,\"size\":1,\"speed\":1,\"isFake\":0,\"visibleTime\":1000,\"judgeArea\":1},{\"type\":2,\"above\":1,\"startTime\":[2,0,1],\"endTime\":[4,0,1],\"positionX\":0,\"yOffset\":0,\"alpha\":255,\"size\":1,\"speed\":1,\"isFake\":0,\"visibleTime\":1000}],\"isCover\":0,\"zOrder\":0}]}"
}

test "rpe parse: structural counts" {
  let c = match @port.parse_rpe(rpe_fixture()) {
    Ok(c) => c
    Err(e) => {
      println("parse failed: \{e}")
      panic()
    }
  }
  assert_eq(c.lines.length(), 1)
  assert_eq(@port.chart_note_count(c), 2)
  assert_eq(c.order.length(), 1)
}

test "bpm list: 120 bpm means 1 beat = 0.5s" {
  let b = @port.bpm_single(120.0)
  assert_true(close_r(@port.bpm_time_beats(b, 1.0), 0.5))
  assert_true(close_r(@port.bpm_time_beats(b, 4.0), 2.0))
  // inverse
  assert_true(close_r(@port.bpm_beat(b, 2.0), 4.0))
}

test "rpe parse: note time and x use phira's factors" {
  let c = match @port.parse_rpe(rpe_fixture()) {
    Ok(c) => c
    Err(_) => panic()
  }
  let n0 = c.lines[0].notes[0]
  // note 0 starts at beat 1 -> 0.5s
  assert_true(close_r(n0.time, 0.5))
  // positionX 675 = RPE_WIDTH / 2 -> x = 1 (right edge)
  assert_true(close_r(@port.anim_now(n0.object.trans_x, 0.0), 1.0))
  // hold (type 2) ends at beat 4 -> 2.0s
  let h = c.lines[0].notes[1]
  let is_hold = @port.kind_is_hold(h.kind)
  assert_true(is_hold)
  match h.kind {
    @port.Hold(et, _) => assert_true(close_r(et, 2.0))
    _ => panic()
  }
}

test "line transform: rotate -1 factor and moveY 2/900" {
  let c = match @port.parse_rpe(rpe_fixture()) {
    Ok(c) => c
    Err(_) => panic()
  }
  let l = c.lines[0]
  // at t = 0 everything is still at the start values
  @port.anim_set_time(l.object.rotation, 0.0)
  @port.anim_set_time(l.object.trans_y, 0.0)
  assert_true(close_r(@port.line_fetch_rot(l, c.lines), 0.0))
  // at beat 2 (1.0s) rotate goes 0 -> 90, but the factor is -1
  @port.anim_set_time(l.object.rotation, 1.0)
  assert_true(close_r(@port.line_fetch_rot(l, c.lines), -90.0))
  // moveY 0 -> 100 with factor 2/900
  @port.anim_set_time(l.object.trans_y, 1.0)
  assert_true(close_r(@port.anim_now(l.object.trans_y, 0.0), 100.0 * 2.0 / 900.0))
}

test "frame export: visible notes carry a finite matrix" {
  let c = match @port.parse_rpe(rpe_fixture()) {
    Ok(c) => c
    Err(_) => panic()
  }
  @port.chart_update(c, 0.5)
  let f = @port.chart_frame(c, 0.5, 0.5625, 1.0, 0.13, true)
  assert_eq(f.lines.length(), 1)
  assert_true(f.notes.length() > 0)
  let d = f.notes[0].draw
  assert_true(d.visible)
  assert_true(close_r(d.mat_a, d.mat_a)) // not NaN
  assert_eq(d.order, 2) // click
}
