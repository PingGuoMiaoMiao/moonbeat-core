///|
/// Thin CLI demo. Not a game — it parses a chart (from a file path argument or
/// a built-in fixture), simulates a full-combo run, and prints judgment stats.
/// File reading uses async/fs, available on native and wasm backends only;
/// the library packages remain multi-target (wasm/wasm-gc/js/native).

const DEMO_CHART : String =
  #|{"formatVersion":3,"offset":0.0,"judgeLineList":[{"bpm":240.0,"notesAbove":[{"type":1,"time":0,"positionX":0.3},{"type":1,"time":4,"positionX":-0.2},{"type":3,"time":8,"holdTime":4,"positionX":0.5},{"type":4,"time":16,"positionX":0.0}],"notesBelow":[{"type":1,"time":2,"positionX":0.1}]}]}

fn count_notes(chart : @core.Chart) -> Int {
  let mut n = 0
  for line in chart.lines {
    n += line.notes.length()
  }
  n
}

fn run(chart_json : String, label : String) -> Unit {
  println("=== MoonBeat Core demo ===")
  println("source: \{label}")
  let chart = match @parse.parse_chart(chart_json) {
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

async fn main {
  let args = @env.args()
  match args {
    [_, path, ..] => {
      let content = @fs.read_text(path) catch {
        err => {
          println("read error: \{err}")
          return
        }
      }
      run(content, path)
    }
    _ => run(DEMO_CHART, "built-in fixture")
  }
}
