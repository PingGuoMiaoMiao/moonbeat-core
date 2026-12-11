///|
/// Frame API for the ported phira play core.
///
/// The host asks for one frame and gets back exactly what phira would submit to
/// the GPU: per-line transforms and per-note affine matrices. No timing, easing
/// or note-position math happens in JavaScript any more.

let g_charts : Array[@port.Chart] = []

let g_last_error : Array[String] = [""]

/// Parse an RPE chart and keep it in the module; returns a handle (>= 0) or -1.
#export_name("mb_port_load")
pub fn port_load(json : String) -> Int {
  match @port.parse_rpe(json) {
    Ok(c) => {
      g_charts.push(c)
      g_last_error[0] = ""
      g_charts.length() - 1
    }
    Err(msg) => {
      g_last_error[0] = msg
      -1
    }
  }
}

/// Last parse error message ("" when the last load succeeded).
#export_name("mb_port_error")
pub fn port_error() -> String {
  g_last_error[0]
}

/// Chart length in seconds (latest note end plus offset).
#export_name("mb_port_end")
pub fn port_end(id : Int) -> Double {
  if id < 0 || id >= g_charts.length() {
    return 0.0
  }
  @port.chart_end_time(g_charts[id])
}

/// Total note count.
#export_name("mb_port_count")
pub fn port_count(id : Int) -> Int {
  if id < 0 || id >= g_charts.length() {
    return 0
  }
  @port.chart_note_count(g_charts[id])
}

/// Judge-line count.
#export_name("mb_port_lines")
pub fn port_lines(id : Int) -> Int {
  if id < 0 || id >= g_charts.length() {
    return 0
  }
  g_charts[id].lines.length()
}

fn num(v : Double) -> String {
  // Compact fixed form avoids exponent notation for typical chart values.
  let s = v.to_string()
  s
}

/// One rendered frame as JSON:
/// `{"t":<time>,"l":[{"r","a","b","c","d","tx","ty","al","cr","cg","cb","ln","th"}],
///   "n":[{"o","k","al","s","a".."f","hb","ht","hh","bl"}]}`
#export_name("mb_port_frame")
pub fn port_frame(id : Int, time : Double, aspect : Double, alpha : Double, note_width : Double) -> String {
  if id < 0 || id >= g_charts.length() {
    return "{\"t\":0,\"l\":[],\"n\":[]}"
  }
  let c = g_charts[id]
  @port.chart_update(c, time)
  let f = @port.chart_frame(c, time, aspect, alpha, note_width, true)
  let ls : Array[String] = []
  for l in f.lines {
    let piece =
      "{\"id\":\{l.id.to_string()},\"r\":\{num(l.rot)},\"a\":\{num(l.mat_a)},\"b\":\{num(l.mat_b)},\"c\":\{num(l.mat_c)},\"d\":\{num(l.mat_d)},\"tx\":\{num(l.mat_tx)},\"ty\":\{num(l.mat_ty)},\"al\":\{num(l.alpha)},\"cr\":\{num(l.color.r)},\"cg\":\{num(l.color.g)},\"cb\":\{num(l.color.b)},\"ln\":\{num(l.half_len)},\"th\":\{num(l.half_thick)},\"bl\":\{if l.show_below { 1 } else { 0 }},\"hc\":\{if l.has_color { 1 } else { 0 }}}"
    ls.push(piece)
  }
  let ns : Array[String] = []
  for fn_ in f.notes {
    let d = fn_.draw
    let piece =
      "{\"li\":\{fn_.line.to_string()},\"id\":\{fn_.id.to_string()},\"o\":\{d.order.to_string()},\"k\":\{d.kind.to_string()},\"al\":\{num(d.alpha)},\"s\":\{num(d.size)},\"a\":\{num(d.mat_a)},\"b\":\{num(d.mat_b)},\"c\":\{num(d.mat_c)},\"d\":\{num(d.mat_d)},\"e\":\{num(d.mat_tx)},\"f\":\{num(d.mat_ty)},\"hb\":\{num(d.hold_bottom)},\"ht\":\{num(d.hold_top)},\"hh\":\{if d.hold_head { 1 } else { 0 }},\"bl\":\{if d.below { 1 } else { 0 }}}"
    ns.push(piece)
  }
  "{\"t\":\{num(time)},\"l\":[\{ls.join(",")}],\"n\":[\{ns.join(",")}]}"
}

/// Note schedule for judgement: `[{"t":<sec>,"k":<0 click|1 hold|2 drag|3 flick>,"d":<end sec>}]`
#export_name("mb_port_schedule")
pub fn port_schedule(id : Int) -> String {
  if id < 0 || id >= g_charts.length() {
    return "[]"
  }
  let parts : Array[String] = []
  for l in g_charts[id].lines {
    for n in l.notes {
      let k = match n.kind {
        @port.Click => 0
        @port.Hold(_, _) => 1
        @port.Drag => 2
        @port.Flick => 3
      }
      let end = match n.kind {
        @port.Hold(et, _) => et
        _ => n.time
      }
      parts.push("{\"t\":\{num(n.time)},\"k\":\{k.to_string()},\"d\":\{num(end)},\"x\":\{num(@port.anim_now(n.object.trans_x, 0.0))}}")
    }
  }
  "[\{parts.join(",")}]"
}

// --- Judgement session (port/session.mbt) ---------------------------------

let g_sessions : Array[@port.Session?] = []

fn session_at(id : Int) -> @port.Session? {
  if id < 0 || id >= g_sessions.length() {
    None
  } else {
    g_sessions[id]
  }
}

/// Create the judgement session bound to a loaded chart; returns its handle.
#export_name("mb_judge_new")
pub fn judge_attach(id : Int) -> Int {
  if id < 0 || id >= g_charts.length() {
    return -1
  }
  let s = @port.session_new(g_charts[id])
  while g_sessions.length() <= id {
    g_sessions.push(None)
  }
  g_sessions[id] = Some(s)
  id
}

/// Clear all judgements, cursors and input state.
#export_name("mb_judge_reset")
pub fn judge_clear(id : Int) -> Unit {
  match session_at(id) {
    Some(s) => @port.session_reset(s)
    None => ()
  }
}

/// Key pressed at music time `t` (phira's `keys_down` path).
#export_name("mb_judge_key")
pub fn judge_key(id : Int, t : Double) -> Unit {
  match session_at(id) {
    Some(s) => @port.session_key_down(s, t)
    None => ()
  }
}

/// Key released (keeps `key_down_count` in sync for hold release detection).
#export_name("mb_judge_release")
pub fn judge_release(id : Int) -> Unit {
  match session_at(id) {
    Some(s) => @port.session_key_up(s)
    None => ()
  }
}

/// Run one judgement frame: `[{"g":<grade>,"x":<note x>,"d":<offset>,"n":<id>}]`.
/// Grade -1 means "hold started"; 0..3 are perfect / good / bad / miss.
#export_name("mb_judge_update")
pub fn judge_update(id : Int, t : Double) -> String {
  match session_at(id) {
    None => "[]"
    Some(s) => {
      @port.session_update(s, t)
      events_json(s)
    }
  }
}

fn events_json(s : @port.Session) -> String {
  let parts : Array[String] = []
  for e in @port.session_take_events(s) {
    let gs = e.grade.to_string()
    let xs = num(e.x)
    let ds = num(e.diff)
    let ns = e.note.to_string()
    let ls = e.line.to_string()
    parts.push("{\"g\":\{gs},\"li\":\{ls},\"x\":\{xs},\"d\":\{ds},\"n\":\{ns}}")
  }
  "[\{parts.join(",")}]"
}

/// Score / accuracy / combo / counts as JSON.
#export_name("mb_judge_stats")
pub fn judge_stats(id : Int) -> String {
  match session_at(id) {
    None => "{}"
    Some(s) => {
      let score = num(@port.session_score(s).to_double())
      let acc = num(@port.session_accuracy(s))
      let combo = @port.session_combo(s).to_string()
      let mx = @port.session_max_combo(s).to_string()
      let p = @port.session_count(s, 0).to_string()
      let g = @port.session_count(s, 1).to_string()
      let b = @port.session_count(s, 2).to_string()
      let m = @port.session_count(s, 3).to_string()
      let tt = @port.session_total(s).to_string()
      "{\"score\":\{score},\"acc\":\{acc},\"combo\":\{combo},\"max\":\{mx},\"p\":\{p},\"g\":\{g},\"b\":\{b},\"m\":\{m},\"total\":\{tt}}"
    }
  }
}

/// `res.config.speed` / screen aspect, needed by the touch path.
#export_name("mb_judge_config")
pub fn judge_config(id : Int, speed : Double, aspect : Double) -> Unit {
  match session_at(id) {
    None => ()
    Some(s) => {
      @port.session_set_speed(s, speed)
      @port.session_set_aspect(s, aspect)
    }
  }
}

/// Pointer down at normalised device coords (x/y in -1..1, y up).
#export_name("mb_judge_touch_down")
pub fn judge_touch_down(id : Int, pointer : Int, x : Double, y : Double, t : Double) -> String {
  match session_at(id) {
    None => "[]"
    Some(s) => {
      @port.session_touch_down(s, pointer, x, y, t)
      events_json(s)
    }
  }
}

/// Pointer moved; may fire a flick.
#export_name("mb_judge_touch_move")
pub fn judge_touch_move(id : Int, pointer : Int, x : Double, y : Double, t : Double) -> String {
  match session_at(id) {
    None => "[]"
    Some(s) => {
      @port.session_touch_move(s, pointer, x, y, t)
      events_json(s)
    }
  }
}

/// Pointer released or cancelled; returns the number of pointers still tracked.
#export_name("mb_judge_touch_up")
pub fn judge_touch_up(id : Int, pointer : Int) -> Int {
  match session_at(id) {
    None => 0
    Some(s) => {
      @port.session_touch_up(s, pointer)
      @port.session_touch_count(s)
    }
  }
}
