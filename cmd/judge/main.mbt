///|
/// Thin CLI demo. Not a game — it parses a built-in chart fixture, simulates a
/// full-combo run, and prints the resulting judgment stats and score.
/// Step 5 limitation: the fixture is embedded, not read from a file path.

const DEMO_CHART : String =
  #|{"formatVersion":3,"offset":0.0,"judgeLineList":[{"bpm":240.0,"notesAbove":[{"type":1,"time":0,"positionX":0.3},{"type":1,"time":4,"positionX":-0.2},{"type":3,"time":8,"holdTime":4,"positionX":0.5},{"type":4,"time":16,"positionX":0.0}],"notesBelow":[{"type":1,"time":2,"positionX":0.1}]}]}

fn count_notes(chart : @core.Chart) -> Int {
  let mut n = 0
  for line in chart.lines {
    n += line.notes.length()
  }
  n
}

fn main {
  println("=== MoonBeat Core demo ===")
  let chart = match @parse.parse_chart(DEMO_CHART) {
    Ok(c) => c
    Err(e) => {
      println("parse error: \{e}")
      return
    }
  }
  let total = count_notes(chart)
  println("parsed: \{chart.lines.length()} line(s), \{total} note(s)")

  // Simulate a full-combo run: every note judged Perfect.
  let mut state = @core.initial_state()
  for _idx in 0..<total {
    state = @core.apply(state, Perfect)
  }
  let acc = @core.accuracy(state, total)
  let sc = @core.score(state, total)
  println("judgement: perfect=\{state.perfect} good=\{state.good} bad=\{state.bad} miss=\{state.miss}")
  println("combo: max=\{state.max_combo}")
  println("accuracy: \{acc}")
  println("score: \{sc}")
}
