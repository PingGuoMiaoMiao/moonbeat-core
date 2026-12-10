///|
/// Phigros-style chart JSON parser (v1 minimal subset).
/// Supported: Tap(type=1), Hold(type=3), Flick(type=4).
/// Rejected explicitly: Drag(type=2). Events are ignored by design.

/// Pull a numeric field out of a Json object, with a clear error message.
fn num_field(obj : Map[String, @json.Json], key : String) -> Result[Double, String] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n)
    Some(_) => Err("\{key} is not a number")
    None => Err("\{key} missing")
  }
}

/// Convert a single note object into a Note (time already in seconds).
fn parse_note(note : @json.Json, bpm : Double, offset : Double) -> Result[@core.Note, String] {
  guard note is Object(obj) else {
    return Err("note is not an object")
  }
  let type_num = match num_field(obj, "type") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let tick = match num_field(obj, "time") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let kind : @core.NoteKind = match type_num.to_int() {
    1 => Tap
    2 => return Err("Drag notes (type=2) are not supported in v1")
    3 => {
      let hold_ticks = match num_field(obj, "holdTime") {
        Ok(h) => h
        Err(_) => 0.0
      }
      Hold(@time.beat_to_seconds(hold_ticks, bpm))
    }
    4 => Flick
    other => return Err("unknown note type: \{other}")
  }
  let position_x = match num_field(obj, "positionX") {
    Ok(x) => x
    Err(_) => 0.0
  }
  let time_sec = @time.apply_offset(@time.beat_to_seconds(tick, bpm), offset)
  Ok({ time: time_sec, position_x, kind })
}

/// Collect a note array (`notesAbove` / `notesBelow`) into core.Note values.
fn parse_note_array(arr : @json.Json, bpm : Double, offset : Double) -> Result[Array[@core.Note], String] {
  guard arr is Array(items) else {
    return Err("notesAbove/notesBelow is not an array")
  }
  let out : Array[@core.Note] = []
  for item in items {
    match parse_note(item, bpm, offset) {
      Ok(note) => out.push(note)
      Err(msg) => return Err(msg)
    }
  }
  Ok(out)
}

/// Append a note array from an optional JSON field into `notes`.
fn append_notes(obj : Map[String, @json.Json], key : String, bpm : Double, offset : Double, notes : Array[@core.Note]) -> Result[Unit, String] {
  match obj.get(key) {
    Some(arr) => match parse_note_array(arr, bpm, offset) {
      Ok(ns) => {
        notes.append(ns)
        Ok(())
      }
      Err(msg) => Err(msg)
    }
    None => Ok(())
  }
}

/// Parse a single judge line object into a core.JudgeLine.
fn parse_line(line : @json.Json, offset : Double) -> Result[@core.JudgeLine, String] {
  guard line is Object(obj) else {
    return Err("judgeLineList entry is not an object")
  }
  let bpm = match num_field(obj, "bpm") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let notes : Array[@core.Note] = []
  match append_notes(obj, "notesAbove", bpm, offset, notes) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match append_notes(obj, "notesBelow", bpm, offset, notes) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok({ bpm, notes })
}

/// Parse a chart JSON string into a Chart.
/// Returns Err with a human-readable message on any unsupported or malformed input.
pub fn parse_chart(input : String) -> Result[@core.Chart, String] {
  let json = @json.parse(input) catch {
    err => return Err("invalid chart JSON: \{err}")
  }
  let offset = match num_field(
    match json {
      Object(o) => o
      _ => return Err("chart root is not an object")
    },
    "offset",
  ) {
    Ok(o) => o
    Err(_) => 0.0
  }
  guard json is { "judgeLineList": Array(lines), .. } else {
    return Err("judgeLineList missing or not an array")
  }
  let out : Array[@core.JudgeLine] = []
  for line in lines {
    match parse_line(line, offset) {
      Ok(l) => out.push(l)
      Err(msg) => return Err(msg)
    }
  }
  Ok({ offset, lines: out })
}

pub fn parse_placeholder() -> Bool {
  true
}
