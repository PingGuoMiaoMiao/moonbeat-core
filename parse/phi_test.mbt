fn kind_name(k : @core.NoteKind) -> String {
  match k {
    Tap => "Tap"
    Hold(_) => "Hold"
    Flick => "Flick"
  }
}

fn unwrap(c : Result[@core.Chart, String]) -> @core.Chart {
  match c {
    Ok(chart) => chart
    Err(_) => panic()
  }
}

test "parse: tap note with bpm conversion" {
  let input =
    #|{"formatVersion":3,"offset":0.0,"judgeLineList":[{"bpm":240.0,"notesAbove":[{"type":1,"time":0,"positionX":0.5}],"notesBelow":[]}]}
  let chart = unwrap(@parse.parse_chart(input))
  assert_eq(chart.offset, 0.0)
  assert_eq(chart.lines.length(), 1)
  let notes = chart.lines[0].notes
  assert_eq(notes.length(), 1)
  assert_eq(kind_name(notes[0].kind), "Tap")
  assert_eq(notes[0].position_x, 0.5)
  assert_eq(notes[0].time, 0.0)
}

test "parse: hold + flick and offset" {
  let input =
    #|{"offset":0.5,"judgeLineList":[{"bpm":120.0,"notesAbove":[{"type":3,"time":4,"holdTime":4,"positionX":0.0},{"type":4,"time":8,"positionX":1.0}]}]}
  let c = unwrap(@parse.parse_chart(input))
  let notes = c.lines[0].notes
  assert_eq(notes.length(), 2)
  assert_eq(kind_name(notes[0].kind), "Hold")
  // 4 ticks @ 120bpm = 0.0625s + offset 0.5 = 0.5625
  assert_eq(notes[0].time, 0.5625)
  assert_eq(kind_name(notes[1].kind), "Flick")
}

test "parse: drag is rejected" {
  let input =
    #|{"judgeLineList":[{"bpm":120.0,"notesAbove":[{"type":2,"time":0}]}]}
  match @parse.parse_chart(input) {
    Err(e) => assert_true(e.contains("Drag"))
    Ok(_) => fail("drag should be rejected")
  }
}

test "parse: invalid json returns error" {
  match @parse.parse_chart("{invalid") {
    Err(_) => assert_true(true)
    Ok(_) => fail("invalid json should error")
  }
}

test "parse: missing judgeLineList returns error" {
  match @parse.parse_chart("{\"offset\":0.0}") {
    Err(e) => assert_true(e.contains("judgeLineList"))
    Ok(_) => fail("missing field should error")
  }
}
