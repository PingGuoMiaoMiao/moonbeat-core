///|
/// Browser-facing bindings for MoonBeat Core.
/// Every exported function uses only primitives (Int / Double / String / Bool)
/// so values cross the MoonBit <-> JavaScript FFI boundary cleanly.
/// The actual game logic lives in core/parse/time; this file is a thin adapter.

fn escape_json(s : String) -> String {
  let mut out = ""
  for c in s {
    match c {
      '"' => out = out + "\\\""
      '\\' => out = out + "\\\\"
      '\n' => out = out + "\\n"
      _ => out = out + "\{c}"
    }
  }
  out
}

fn kind_code(kind : @core.NoteKind) -> Int {
  match kind {
    Tap => 1
    Hold(_) => 3
    Flick => 4
  }
}

fn hold_duration(kind : @core.NoteKind) -> Double {
  match kind {
    Hold(d) => d
    _ => 0.0
  }
}

/// Version string, useful as a smoke test that the module loaded.
#export_name("mb_version")
pub fn version() -> String {
  "0.1.0"
}

/// T-unit -> seconds. Exposed so the frontend can place notes on a timeline.
#export_name("mb_beat_to_seconds")
pub fn beat_to_seconds(ticks : Double, bpm : Double) -> Double {
  @time.beat_to_seconds(ticks, bpm)
}

/// Classify a timing delta (seconds) into a grade code:
/// 0 = Perfect, 1 = Good, 2 = Bad, 3 = Miss.
#export_name("mb_grade")
pub fn grade(delta : Double) -> Int {
  match @core.grade(delta) {
    Perfect => 0
    Good => 1
    Bad => 2
    Miss => 3
  }
}

fn mk_state(perfect : Int, good : Int, bad : Int, miss : Int, max_combo : Int) -> @core.JudgeState {
  { combo: 0, max_combo, perfect, good, bad, miss }
}

/// Accuracy in [0.0, 1.0], computed by core::accuracy.
#export_name("mb_accuracy")
pub fn accuracy(perfect : Int, good : Int, bad : Int, total : Int) -> Double {
  @core.accuracy(mk_state(perfect, good, bad, 0, 0), total)
}

/// Final million-score, computed by core::score.
#export_name("mb_score")
pub fn score(perfect : Int, good : Int, bad : Int, miss : Int, max_combo : Int, total : Int) -> Int {
  @core.score(mk_state(perfect, good, bad, miss, max_combo), total)
}

/// Parse a Phigros-style chart JSON string via core/parse and return a compact
/// JSON string the frontend can JSON.parse:
///   { "ok": true, "count": N,
///     "notes": [ {"t": <seconds>, "x": <posX>, "k": <1|3|4>, "d": <hold secs>}, ... ] }
/// or on failure: { "ok": false, "error": "<message>" }
#export_name("mb_parse")
pub fn parse(json : String) -> String {
  match @parse.parse_chart(json) {
    Err(msg) => "{\"ok\":false,\"error\":\"\{escape_json(msg)}\"}"
    Ok(chart) => {
      let parts : Array[String] = []
      let mut count = 0
      for line in chart.lines {
        for note in line.notes {
          let piece =
            "{\"t\":\{note.time.to_string()},\"x\":\{note.position_x.to_string()},\"k\":\{kind_code(note.kind)},\"d\":\{hold_duration(note.kind).to_string()}}"
          parts.push(piece)
          count += 1
        }
      }
      let joined = parts.join(",")
      "{\"ok\":true,\"count\":\{count.to_string()},\"notes\":[\{joined}]}"
    }
  }
}
