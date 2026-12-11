///|
/// One-to-one port of phira `prpr/src/parse/rpe.rs` (GPL-3.0-only) - the RPE
/// chart format: BPM list, event layers, speed integration, notes.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.
///
/// Bezier (`bezier != 0`) easing is not ported yet: those events fall back to
/// their `easingType`, which is the only documented difference from upstream.

/// RPE canvas size (phira `RPE_WIDTH` / `RPE_HEIGHT`).
pub const RPE_WIDTH : Double = 1350.0
pub const RPE_HEIGHT_ : Double = 900.0

/// phira `HEIGHT_RATIO`, used by the speed integral.
pub const HEIGHT_RATIO : Double = 0.83175

/// phira `SPEED_RATIO`
pub const SPEED_RATIO : Double = 10.0 / 45.0 / 0.83175

/// phira `ChartSettings { line_length_scale: 4000. / RPE_WIDTH / 6. }`
pub const RPE_LINE_LENGTH_SCALE : Double = 4000.0 / 1350.0 / 6.0

/// `RPE_TWEEN_MAP[easingType]` - RPE easing index to internal tween id.
pub fn rpe_tween_id(t : Int) -> Int {
  let table : Array[Int] = [
    2, 2, 4, 3, 7, 6, 5, 8, 10, 9, 13, 12, 11, 14, 16, 15, 19, 18, 22, 21, 25, 24, 23,
    26, 28, 27, 31, 30, 32, 29,
  ]
  let idx = if t < 1 { 1 } else { t }
  if idx < 0 || idx >= table.length() {
    2
  } else {
    table[idx]
  }
}

// ---------------------------------------------------------------- json helpers

fn jobj_of(j : @json.Json) -> Map[String, @json.Json]? {
  match j {
    Object(o) => Some(o)
    _ => None
  }
}

fn jnum(o : Map[String, @json.Json], k : String) -> Double? {
  match o.get(k) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

fn jnum_d(o : Map[String, @json.Json], k : String, d : Double) -> Double {
  match jnum(o, k) {
    Some(n) => n
    None => d
  }
}

fn jint_d(o : Map[String, @json.Json], k : String, d : Int) -> Int {
  match jnum(o, k) {
    Some(n) => n.to_int()
    None => d
  }
}

fn jbool(o : Map[String, @json.Json], k : String, d : Bool) -> Bool {
  match o.get(k) {
    Some(True) => true
    Some(False) => false
    Some(Number(n, ..)) => n != 0.0
    _ => d
  }
}

fn jarr(o : Map[String, @json.Json], k : String) -> Array[@json.Json] {
  match o.get(k) {
    Some(Array(a)) => a
    _ => []
  }
}

fn jobj(o : Map[String, @json.Json], k : String) -> Map[String, @json.Json]? {
  match o.get(k) {
    Some(Object(m)) => Some(m)
    _ => None
  }
}

fn jstr_d(o : Map[String, @json.Json], k : String, d : String) -> String {
  match o.get(k) {
    Some(String(s)) => s
    _ => d
  }
}

/// RPE `Triple(i, n, d)`; a JSON array of three numbers.
fn parse_triple(o : Map[String, @json.Json], k : String) -> Triple {
  match o.get(k) {
    Some(Array(a)) =>
      if a.length() >= 3 {
        let i = match a[0] {
          Number(n, ..) => n.to_int()
          _ => 0
        }
        let n2 = match a[1] {
          Number(x, ..) => x.to_int()
          _ => 0
        }
        let d = match a[2] {
          Number(x, ..) => x.to_int()
          _ => 1
        }
        triple(i, n2, d)
      } else {
        triple(0, 0, 1)
      }
    _ => triple(0, 0, 1)
  }
}

// --------------------------------------------------------------------- events

/// One RPE animation event (`RPEEvent`).
priv struct Ev {
  start : Double
  end : Double
  st : Triple
  et : Triple
  easing : Int
  el : Double
  er : Double
  bezier : Int
}

fn parse_event(j : @json.Json) -> Ev? {
  match jobj_of(j) {
    Some(o) => {
      let st = parse_triple(o, "startTime")
      let et = parse_triple(o, "endTime")
      Some({
        start: jnum_d(o, "start", 0.0),
        end: jnum_d(o, "end", 0.0),
        st: st,
        et: et,
        easing: jint_d(o, "easingType", 1),
        el: jnum_d(o, "easingLeft", 0.0),
        er: jnum_d(o, "easingRight", 1.0),
        bezier: jint_d(o, "bezier", 0),
      })
    }
    None => None
  }
}

/// Event tween: `(id, left, right)`, honouring phira's ClampedTween rules.
fn event_tween(e : Ev) -> (Int, Double, Double) {
  // TODO: `e.bezier` custom curves are not ported; fall back to easingType.
  let _bezier = e.bezier
  let id = rpe_tween_id(e.easing)
  let mut left = e.el
  let mut right = e.er
  if left < 0.0 {
    left = 0.0
  }
  if right > 1.0 {
    right = 1.0
  }
  // phira: `tween <= 2 || (left == 0 && right == 1) || left >= right` -> no clamp
  if id <= 2 || left >= right || (left == 0.0 && right == 1.0) {
    (id, 0.0, 1.0)
  } else {
    (id, left, right)
  }
}

/// `parse_events` - `Some(default)` inserts a keyframe at t=0 when the first
/// event starts after beat 0.
fn parse_events(bpm : BpmList, evs : Array[Ev], factor : Double, default : Double?) -> Anim[Double] {
  if evs.length() == 0 {
    return anim_empty()
  }
  let kfs : Array[Keyframe[Double]] = []
  match default {
    Some(d) =>
      if triple_beats(evs[0].st) > 0.0 {
        kfs.push(kf(0.0, d * factor, 0))
      }
    None => ()
  }
  for e in evs {
    let (tid, cl, cr) = event_tween(e)
    kfs.push(kf_clamped(bpm_time(bpm, e.st), e.start * factor, tid, cl, cr))
    kfs.push(kf(bpm_time(bpm, e.et), e.end * factor, 0))
  }
  anim_make(kfs)
}

fn events_of(o : Map[String, @json.Json], k : String) -> Array[Ev] {
  let out : Array[Ev] = []
  for j in jarr(o, k) {
    match parse_event(j) {
      Some(e) => out.push(e)
      None => ()
    }
  }
  out
}

/// Collect one channel across all `eventLayers`.
fn layer_events(layers : Array[Map[String, @json.Json]], k : String) -> Array[Array[Ev]] {
  let out : Array[Array[Ev]] = []
  for l in layers {
    let es = events_of(l, k)
    if es.length() > 0 {
      out.push(es)
    }
  }
  out
}

/// `events_with_factor` - chain per-layer anims, then scale by `factor`.
fn events_with_factor(bpm : BpmList, layers : Array[Map[String, @json.Json]], k : String, factor : Double, default : Double?) -> Anim[Double] {
  let grouped = layer_events(layers, k)
  if grouped.length() == 0 {
    return anim_fixed(0.0)
  }
  let anis : Array[Anim[Double]] = []
  for es in grouped {
    anis.push(parse_events(bpm, es, factor, default))
  }
  anim_chain(anis)
}

/// `extended.*Events` channel (single layer, not chained).
fn ext_events(o : Map[String, @json.Json], k : String) -> Array[Ev] {
  events_of(o, k)
}

// ------------------------------------------------------- speed -> height

fn sort_doubles(a : Array[Double]) -> Unit {
  let n = a.length()
  let mut i = 1
  while i < n {
    let v = a[i]
    let mut j = i
    while j > 0 && a[j - 1] > v {
      a[j] = a[j - 1]
      j = j - 1
    }
    a[j] = v
    i = i + 1
  }
}

fn dedup_doubles(a : Array[Double]) -> Array[Double] {
  let out : Array[Double] = []
  for v in a {
    let mut dup = false
    if out.length() > 0 {
      let last = out[out.length() - 1]
      let d = last - v
      let ad = if d < 0.0 { -d } else { d }
      if ad < 0.00001 {
        dup = true
      }
    }
    if !dup {
      out.push(v)
    }
  }
  out
}

/// `parse_speed_events_legacy` - converts speed events into the line `height`
/// animation by numerically integrating speed (the value is `∫ v dt`).
fn parse_speed_legacy(bpm : BpmList, layers : Array[Map[String, @json.Json]], max_time : Double) -> Anim[Double] {
  let grouped = layer_events(layers, "speedEvents")
  if grouped.length() == 0 {
    return anim_empty()
  }
  let anis : Array[Anim[Double]] = []
  let pts : Array[Double] = []
  for es in grouped {
    let kfs : Array[Keyframe[Double]] = []
    for e in es {
      kfs.push(kf(bpm_time(bpm, e.st), e.start * SPEED_RATIO, 2))
      kfs.push(kf(bpm_time(bpm, e.et), e.end * SPEED_RATIO, 0))
    }
    let an = anim_make(kfs)
    for t in anim_times(an) {
      pts.push(t)
    }
    anis.push(an)
  }
  if anis.length() == 0 {
    return anim_empty()
  }
  pts.push(max_time)
  sort_doubles(pts)
  let pts1 = dedup_doubles(pts)
  let sani = anim_chain(anis)
  // insert sign-change crossings of the speed curve
  let extra : Array[Double] = []
  let mut i = 0
  while i + 1 < pts1.length() {
    let t0 = pts1[i]
    let t1 = pts1[i + 1]
    anim_set_time(sani, t0)
    let s0 = anim_now(sani, 0.0)
    anim_set_time(sani, t1 - 0.0001)
    let s1 = anim_now(sani, 0.0)
    if s0 * s1 < 0.0 {
      let denom = s0 - s1
      if denom != 0.0 {
        extra.push(t0 + (t1 - t0) * (s0 / denom))
      }
    }
    i = i + 1
  }
  for x in extra {
    pts1.push(x)
  }
  sort_doubles(pts1)
  let pts2 = dedup_doubles(pts1)
  let kfs : Array[Keyframe[Double]] = []
  let mut height = 0.0
  let mut i2 = 0
  while i2 + 1 < pts2.length() {
    let t0 = pts2[i2]
    let t1 = pts2[i2 + 1]
    anim_set_time(sani, t0)
    let s0 = anim_now(sani, 0.0)
    anim_set_time(sani, t1 - 0.0001)
    let s1 = anim_now(sani, 0.0)
    let diff = s0 - s1
    let adiff = if diff < 0.0 { -diff } else { diff }
    if adiff < 0.00001 {
      kfs.push(kf(t0, height, 2))
    } else {
      let abs0 = if s0 < 0.0 { -s0 } else { s0 }
      let abs1 = if s1 < 0.0 { -s1 } else { s1 }
      if abs0 > abs1 {
        // quadOut (id 7) clamped to 0..(1 - end/start)
        let bound = if s0 == 0.0 { 1.0 } else { 1.0 - s1 / s0 }
        kfs.push(kf_clamped(t0, height, 7, 0.0, bound))
      } else {
        // quadIn (id 6) clamped to (start/end)..1
        let lower = if s1 == 0.0 { 0.0 } else { s0 / s1 }
        kfs.push(kf_clamped(t0, height, 6, lower, 1.0))
      }
    }
    height = height + (s0 + s1) * (t1 - t0) / 2.0
    i2 = i2 + 1
  }
  if kfs.length() == 0 {
    return anim_empty()
  }
  kfs.push(kf(max_time, height, 0))
  anim_make(kfs)
}

// ---------------------------------------------------------------- note parse

fn parse_note(j : @json.Json, bpm : BpmList, height : Anim[Double]) -> Note? {
  match jobj_of(j) {
    Some(o) => {
      let kind_num = jint_d(o, "type", 1)
      let st = parse_triple(o, "startTime")
      let time = bpm_time(bpm, st)
      anim_set_time(height, time)
      let note_height = anim_now(height, 0.0)
      let speed = jnum_d(o, "speed", 1.0)
      let y_offset = jnum_d(o, "yOffset", 0.0) * 2.0 / RPE_HEIGHT_ * speed
      let kind = if kind_num == 1 {
        note_click()
      } else if kind_num == 2 {
        let et = parse_triple(o, "endTime")
        let end_time = bpm_time(bpm, et)
        anim_set_time(height, end_time)
        note_hold(end_time, anim_now(height, 0.0))
      } else if kind_num == 3 {
        note_flick()
      } else {
        note_drag()
      }
      let alpha_raw = jnum_d(o, "alpha", 255.0)
      let visible_time = jnum_d(o, "visibleTime", 0.0)
      let alpha_anim = if visible_time >= time {
        if alpha_raw >= 255.0 {
          anim_empty()
        } else {
          anim_fixed(alpha_raw / 255.0)
        }
      } else {
        let a = (if alpha_raw > 255.0 { 255.0 } else { alpha_raw }) / 255.0
        anim_make([kf(0.0, 0.0, 0), kf(time - visible_time, a, 0)])
      }
      let size = jnum_d(o, "size", 1.0)
      let px = jnum_d(o, "positionX", 0.0) / (RPE_WIDTH / 2.0)
      let obj = {
        alpha: alpha_anim,
        scale_x: anim_fixed(size),
        scale_y: anim_fixed(size),
        rotation: anim_empty(),
        trans_x: anim_fixed(px),
        trans_y: anim_fixed(y_offset),
      }
      let n = {
        object: obj,
        kind: kind,
        time: time,
        height: note_height,
        speed: speed,
        color: clr(1.0, 1.0, 1.0, 1.0),
        fx_color: None,
        judge_area: jnum_d(o, "judgeArea", 1.0),
        above: jnum_d(o, "above", 1.0) == 1.0,
        multiple_hint: false,
        fake: jnum_d(o, "isFake", 0.0) != 0.0,
        judge: NotJudged,
      }
      Some(n)
    }
    None => None
  }
}

// --------------------------------------------------------------- line parse

/// `parse_ctrl_events` - each event's easing governs the interval **ending** at
/// that event's x, so the tween assignment is shifted by one.
fn parse_ctrl_events(o : Map[String, @json.Json], k : String) -> Anim[Double] {
  let raw = jarr(o, k)
  if raw.length() == 0 {
    return anim_empty()
  }
  let xs : Array[Double] = []
  let vals : Array[Double] = []
  for j in raw {
    match jobj_of(j) {
      Some(m) => {
        xs.push(jnum_d(m, "x", 0.0))
        vals.push(jnum_d(m, "value", 1.0))
      }
      None => ()
    }
  }
  if xs.length() == 0 {
    return anim_empty()
  }
  if xs.length() == 2 && vals.length() == 2 && (vals[0] - 1.0 < 0.0001 && 1.0 - vals[0] < 0.0001) {
    return anim_empty()
  }
  let kfs : Array[Keyframe[Double]] = []
  let mut i = 0
  while i < xs.length() {
    let tid = if i + 1 < raw.length() {
      match jobj_of(raw[i + 1]) {
        Some(m) => rpe_tween_id(jint_d(m, "easing", 1))
        None => 2
      }
    } else {
      0
    }
    kfs.push(kf(xs[i], vals[i], tid))
    i = i + 1
  }
  anim_make(kfs)
}

fn parse_line(j : @json.Json, bpm : BpmList, max_time : Double) -> JudgeLine? {
  match jobj_of(j) {
    Some(o) => {
      let layers : Array[Map[String, @json.Json]] = []
      for l in jarr(o, "eventLayers") {
        match jobj_of(l) {
          Some(m) => layers.push(m)
          None => ()
        }
      }
      let ext = jobj(o, "extended")
      let height = parse_speed_legacy(bpm, layers, max_time)
      // notes
      let notes : Array[Note] = []
      for nj in jarr(o, "notes") {
        match parse_note(nj, bpm, height) {
          Some(n) => notes.push(n)
          None => ()
        }
      }
      let rot = events_with_factor(bpm, layers, "rotateEvents", -1.0, None)
      let trans_x = events_with_factor(bpm, layers, "moveXEvents", 2.0 / RPE_WIDTH, None)
      let trans_y = events_with_factor(bpm, layers, "moveYEvents", 2.0 / RPE_HEIGHT_, None)
      let alpha = events_with_factor(bpm, layers, "alphaEvents", 1.0 / 255.0, None)
      // scale: factor 1 for line.png, otherwise 2 / RPE_WIDTH
      let texture = jstr_d(o, "Texture", "")
      let scale_factor = if texture == "line.png" { 1.0 } else { 2.0 / RPE_WIDTH }
      let (sx, sy) = match ext {
        Some(e) => {
          let ex = ext_events(e, "scaleXEvents")
          let ey = ext_events(e, "scaleYEvents")
          let ax = if ex.length() == 0 {
            anim_fixed(scale_factor)
          } else {
            parse_events(bpm, ex, scale_factor, None)
          }
          let ay = if ey.length() == 0 {
            anim_fixed(scale_factor)
          } else {
            parse_events(bpm, ey, scale_factor, None)
          }
          (ax, ay)
        }
        None => (anim_fixed(scale_factor), anim_fixed(scale_factor))
      }
      let incline = match ext {
        Some(e) => {
          let ie = ext_events(e, "inclineEvents")
          if ie.length() == 0 {
            anim_empty()
          } else {
            parse_events(bpm, ie, 1.0, Some(0.0))
          }
        }
        None => anim_empty()
      }
      let color = match ext {
        Some(e) => parse_color_events(bpm, jarr(e, "colorEvents"))
        None => anim_empty()
      }
      let parent_raw = jint_d(o, "father", -1)
      let parent = if parent_raw < 0 { None } else { Some(parent_raw) }
      let ui = jint_d(o, "attachUI", 0)
      let line = {
        object: {
          alpha: alpha,
          scale_x: sx,
          scale_y: sy,
          rotation: rot,
          trans_x: trans_x,
          trans_y: trans_y,
        },
        ctrl_obj: {
          alpha: parse_ctrl_events(o, "alphaControl"),
          size: parse_ctrl_events(o, "sizeControl"),
          pos: parse_ctrl_events(o, "posControl"),
          y: parse_ctrl_events(o, "yControl"),
        },
        height: height,
        incline: incline,
        color: color,
        notes: notes,
        parent: parent,
        rot_with_parent: jbool(o, "rotateWithFather", false),
        z_index: jint_d(o, "zOrder", 0),
        show_below: jint_d(o, "isCover", 0) != 1,
        attach_ui: ui,
      }
      line_sort_notes(line)
      Some(line)
    }
    None => None
  }
}

/// `colorEvents` - RPE stores `[r, g, b]` arrays; phira builds an `Anim<Color>`.
fn parse_color_events(bpm : BpmList, evs : Array[@json.Json]) -> Anim[Clr] {
  let kfs : Array[Keyframe[Clr]] = []
  for j in evs {
    match jobj_of(j) {
      Some(o) => {
        let start = rgb_of(o, "start")
        let end = rgb_of(o, "end")
        let st = parse_triple(o, "startTime")
        let et = parse_triple(o, "endTime")
        let (tid, cl, cr) = event_tween({
          start: 0.0,
          end: 0.0,
          st: st,
          et: et,
          easing: jint_d(o, "easingType", 1),
          el: jnum_d(o, "easingLeft", 0.0),
          er: jnum_d(o, "easingRight", 1.0),
          bezier: jint_d(o, "bezier", 0),
        })
        kfs.push(kf_clamped(bpm_time(bpm, st), start, tid, cl, cr))
        kfs.push(kf(bpm_time(bpm, et), end, 0))
      }
      None => ()
    }
  }
  if kfs.length() == 0 {
    anim_empty()
  } else {
    anim_make(kfs)
  }
}

/// Parse an RPE `[r, g, b]` triple into a color.
fn rgb_of(o : Map[String, @json.Json], k : String) -> Clr {
  match o.get(k) {
    Some(Array(a)) =>
      if a.length() >= 3 {
        let r = match a[0] {
          Number(n, ..) => n
          _ => 0.0
        }
        let g = match a[1] {
          Number(n, ..) => n
          _ => 0.0
        }
        let b = match a[2] {
          Number(n, ..) => n
          _ => 0.0
        }
        clr(r / 255.0, g / 255.0, b / 255.0, 1.0)
      } else {
        clr(1.0, 1.0, 1.0, 1.0)
      }
    _ => clr(1.0, 1.0, 1.0, 1.0)
  }
}

// ----------------------------------------------------------------- entry point

/// Parse an RPE chart (JSON string) into the ported chart model.
pub fn parse_rpe(input : String) -> Result[Chart, String] {
  let json = @json.parse(input) catch {
    err => return Err("invalid RPE JSON: \{err}")
  }
  let root = match jobj_of(json) {
    Some(o) => o
    None => return Err("RPE root is not an object")
  }
  // BPM list
  let bpm_raw = jarr(root, "bpmList")
  let ranges : Array[(Double, Double)] = []
  for b in bpm_raw {
    match jobj_of(b) {
      Some(o) => {
        let beats = triple_beats(parse_triple(o, "startTime"))
        ranges.push((beats, jnum_d(o, "bpm", 120.0)))
      }
      None => ()
    }
  }
  let bpm = bpm_list_new(ranges)
  // max time: latest note end / event end
  let lines_raw = jarr(root, "judgeLineList")
  let mut max_time = 0.0
  for l in lines_raw {
    match jobj_of(l) {
      Some(o) => {
        for nj in jarr(o, "notes") {
          match jobj_of(nj) {
            Some(n) => {
              let t = bpm_time(bpm, parse_triple(n, "endTime"))
              if t > max_time {
                max_time = t
              }
            }
            None => ()
          }
        }
      }
      None => ()
    }
  }
  let max_time = max_time + 1.0
  let chart_scale = RPE_LINE_LENGTH_SCALE
  let lines : Array[JudgeLine] = []
  for l in lines_raw {
    match parse_line(l, bpm, max_time) {
      Some(line) => lines.push(line)
      None => ()
    }
  }
  let offset_ms = match root.get("metadata") {
    Some(Object(m)) => jnum_d(m, "offset", 0.0)
    _ => 0.0
  }
  Ok(chart_new(offset_ms / 1000.0, lines, bpm, chart_scale, false, false))
}
