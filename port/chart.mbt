///|
/// One-to-one port of phira `prpr/src/core/chart.rs` (GPL-3.0-only) - orchestration
/// plus the frame export that replaces phira's GPU submission.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// Visible world half-height plus margin; phira culls notes beyond the viewport.
pub const VIEW_CULL_ABOVE : Double = 1.5

/// Per-frame state of one judge line.
pub struct FrameLine {
  /// real judge-line index; `lines` is z-sorted, so the host must not use the
  /// array position as an id
  id : Int
  /// rotation in degrees (`fetch_rot`)
  rot : Double
  /// full transform (`now_transform`)
  mat_a : Double
  mat_b : Double
  mat_c : Double
  mat_d : Double
  mat_tx : Double
  mat_ty : Double
  alpha : Double
  color : Clr
  height : Double
  incline_sin : Double
  half_len : Double
  half_thick : Double
  show_below : Bool
  z_index : Int
  attach_ui : Int
  /// false when the chart drives the line color (phira uses the FC/AP indicator otherwise)
  has_color : Bool
}

/// A note draw state tagged with its judge line.
pub struct FrameNote {
  line : Int
  /// index of this note inside `line.notes`, so the host can match a judge
  /// event back to the exact sprite (hold particles, hit FX placement).
  id : Int
  draw : NoteDraw
}

/// One rendered frame: everything the host needs, nothing it has to derive.
pub struct Frame {
  time : Double
  lines : Array[FrameLine]
  notes : Array[FrameNote]
}

/// Chart parse result minus GPU resources.
pub struct Chart {
  offset : Double
  lines : Array[JudgeLine]
  bpm : BpmList
  line_length_scale : Double
  reference_y_axis : Bool
  hold_partial_cover : Bool
  /// line indices in z-index ascending order, excluding attach-ui lines
  order : Array[Int]
  /// attach-ui slot -> line index (-1 = none), slots 1..7
  attach_ui : Array[Int]
}

/// `Chart::new` - builds the z-ordered line list and the attach-ui table.
pub fn chart_new(offset : Double, lines : Array[JudgeLine], bpm : BpmList, line_length_scale : Double, reference_y_axis : Bool, hold_partial_cover : Bool) -> Chart {
  let attach : Array[Int] = [-1, -1, -1, -1, -1, -1, -1]
  let order : Array[Int] = []
  let mut i = 0
  while i < lines.length() {
    let ui = lines[i].attach_ui
    if ui >= 1 && ui <= 7 {
      attach[ui - 1] = i
    } else {
      order.push(i)
    }
    i = i + 1
  }
  // sort by (z_index, index)
  let n = order.length()
  let mut a = 1
  while a < n {
    let item = order[a]
    let mut b = a
    while b > 0 && {
      let x = order[b - 1]
      let xi = lines[x].z_index
      let ii = lines[item].z_index
      xi > ii || (xi == ii && x > item)
    } {
      order[b] = order[b - 1]
      b = b - 1
    }
    order[b] = item
    a = a + 1
  }
  {
    offset: offset,
    lines: lines,
    bpm: bpm,
    line_length_scale: line_length_scale,
    reference_y_axis: reference_y_axis,
    hold_partial_cover: hold_partial_cover,
    order: order,
    attach_ui: attach,
  }
}

/// `Chart::update` - advance every animation to `time`.
pub fn chart_update(c : Chart, time : Double) -> Unit {
  for l in c.lines {
    line_set_time(l, time)
  }
}

/// `Chart::reset` - clear all judgements.
pub fn chart_reset(c : Chart) -> Unit {
  for l in c.lines {
    for n in l.notes {
      note_set_judge(n, NotJudged)
    }
  }
}

/// Build the render frame for `time`.
///
/// This is where phira would issue GPU draws; instead we return the exact
/// matrices/transforms so the host can reproduce the frame verbatim.
pub fn chart_frame(c : Chart, time : Double, aspect : Double, alpha : Double, note_width : Double, uniform_scale : Bool) -> Frame {
  let cx = ctx(time, aspect, alpha, note_width, uniform_scale)
  let out_lines : Array[FrameLine] = []
  let out_notes : Array[FrameNote] = []
  for id in c.order {
    let l = c.lines[id]
    let lh = line_height(l)
    let cfg = render_cfg_cull(render_cfg(lh, 1.0 / 0.0, l.show_below, line_incline_sin(l), c.hold_partial_cover), VIEW_CULL_ABOVE)
    let m = line_now_transform(l, c.lines, aspect)
    let line_alpha = object_alpha(l.object) * alpha
    let color = match anim_now_opt(l.color) {
      Some(v) => v
      None => clr(1.0, 1.0, 1.0, 1.0)
    }
    out_lines.push({
      id: id,
      rot: line_fetch_rot(l, c.lines),
      mat_a: m.a,
      mat_b: m.b,
      mat_c: m.c,
      mat_d: m.d,
      mat_tx: m.tx,
      mat_ty: m.ty,
      alpha: line_alpha,
      color: color,
      height: lh,
      incline_sin: line_incline_sin(l),
      half_len: line_half_len(c.line_length_scale, c.reference_y_axis, aspect),
      half_thick: line_half_thickness(c.reference_y_axis, aspect),
      show_below: l.show_below,
      z_index: l.z_index,
      attach_ui: l.attach_ui,
      has_color: !anim_is_default(l.color),
    })
    for i, n in l.notes {
      let d = note_render(n, cx, cfg, !n.above)
      if d.visible {
        out_notes.push({ line: id, id: i, draw: d })
      }
    }
  }
  { time: time, lines: out_lines, notes: out_notes }
}

/// Note count of the whole chart.
pub fn chart_note_count(c : Chart) -> Int {
  let mut total = 0
  for l in c.lines {
    total = total + l.notes.length()
  }
  total
}

/// Chart end time (latest note, including hold tails) plus `offset`.
pub fn chart_end_time(c : Chart) -> Double {
  let mut end = 0.0
  for l in c.lines {
    for n in l.notes {
      let t = match n.kind {
        Hold(et, _) => et
        _ => n.time
      }
      if t > end {
        end = t
      }
    }
  }
  end + c.offset
}
