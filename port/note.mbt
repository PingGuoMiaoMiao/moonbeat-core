///|
/// One-to-one port of phira `prpr/src/core/note.rs` (GPL-3.0-only).
/// Render state is computed here; the host only rasterises the returned values.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// Hold particle interval (seconds, scaled by chart speed in phira).
pub const HOLD_PARTICLE_INTERVAL : Double = 0.15

/// Note fade-out duration after its time has passed.
pub const FADEOUT_TIME : Double = 0.16

/// How long a missed note keeps falling before disappearing.
pub const BAD_TIME : Double = 0.5

/// RPE canvas height, used by `init_ctrl_obj`.
pub const RPE_HEIGHT : Double = 900.0

/// `NoteKind` - the four note types phira supports.
pub enum NoteKind {
  Click
  /// `Hold(end_time, end_height)`
  Hold(Double, Double)
  Flick
  Drag
}

/// Constructors (enum payloads are read-only outside the defining package).
pub fn note_click() -> NoteKind { Click }
pub fn note_flick() -> NoteKind { Flick }
pub fn note_drag() -> NoteKind { Drag }
pub fn note_hold(end_time : Double, end_height : Double) -> NoteKind {
  Hold(end_time, end_height)
}

/// Whether this note is a hold.
pub fn kind_is_hold(k : NoteKind) -> Bool {
  match k {
    Hold(_, _) => true
    _ => false
  }
}

/// `NoteKind::order()` - draw order: Hold 0, Drag 1, Click 2, Flick 3.
pub fn kind_order(k : NoteKind) -> Int {
  match k {
    Hold(_, _) => 0
    Drag => 1
    Click => 2
    Flick => 3
  }
}

/// A note on a judge line.
pub struct Note {
  object : Object
  kind : NoteKind
  time : Double
  height : Double
  speed : Double
  color : Clr
  fx_color : Clr?
  judge_area : Double
  above : Bool
  multiple_hint : Bool
  fake : Bool
  mut judge : JudgeStatus
}

/// Per-frame render context (phira `Resource` subset needed by notes).
pub struct Ctx {
  time : Double
  aspect : Double
  alpha : Double
  note_width : Double
  uniform_scale : Bool
}

/// Construct a render context.
pub fn ctx(time : Double, aspect : Double, alpha : Double, note_width : Double, uniform_scale : Bool) -> Ctx {
  {
    time: time,
    aspect: aspect,
    alpha: alpha,
    note_width: note_width,
    uniform_scale: uniform_scale,
  }
}

/// Per-line render config (phira `RenderConfig`).
pub struct RenderCfg {
  line_height : Double
  appear_before : Double
  draw_below : Bool
  incline_sin : Double
  hold_partial_cover : Bool
  /// phira's aggressive culling bound: notes farther than this above the line
  /// are not drawn (`limit = height_above / speed`).
  cull_above : Double
}

/// Construct a render config. `appear_before` uses `1.0/0.0` for "infinite".
pub fn render_cfg(line_height : Double, appear_before : Double, draw_below : Bool, incline_sin : Double, hold_partial_cover : Bool) -> RenderCfg {
  {
    line_height: line_height,
    appear_before: appear_before,
    draw_below: draw_below,
    incline_sin: incline_sin,
    hold_partial_cover: hold_partial_cover,
    cull_above: 1.0 / 0.0,
  }
}

/// Copy a config with a culling bound (phira's `aggressive` viewport test).
pub fn render_cfg_cull(c : RenderCfg, cull_above : Double) -> RenderCfg {
  {
    line_height: c.line_height,
    appear_before: c.appear_before,
    draw_below: c.draw_below,
    incline_sin: c.incline_sin,
    hold_partial_cover: c.hold_partial_cover,
    cull_above: cull_above,
  }
}

/// Construct a note with phira's defaults.
pub fn note_new(kind : NoteKind, time : Double, height : Double, x : Double, above : Bool) -> Note {
  let obj = {
    alpha: anim_empty(),
    scale_x: anim_empty(),
    scale_y: anim_empty(),
    rotation: anim_empty(),
    trans_x: anim_fixed(x),
    trans_y: anim_empty(),
  }
  {
    object: obj,
    kind: kind,
    time: time,
    height: height,
    speed: 1.0,
    color: clr(1.0, 1.0, 1.0, 1.0),
    fx_color: None,
    judge_area: 0.0,
    above: above,
    multiple_hint: false,
    fake: false,
    judge: NotJudged,
  }
}

/// `Note::rotation(&line)`
pub fn note_rotation(n : Note, line_rot : Double) -> Double {
  line_rot + (if n.above { 0.0 } else { 180.0 })
}

/// `Note::plain()`
pub fn note_plain(n : Note) -> Bool {
  !n.fake && !kind_is_hold(n.kind) && anim_len(n.object.trans_y) <= 1
}

/// `Note::init_ctrl_obj` - feeds `(height - line_height + trans_y / speed) * RPE_HEIGHT / 2`.
pub fn note_init_ctrl(n : Note, c : CtrlObject, line_height : Double) -> Unit {
  let ty = anim_now(n.object.trans_y, 0.0)
  ctrl_set_height(c, (n.height - line_height + ty / n.speed) * RPE_HEIGHT / 2.0)
}

/// `Note::now_transform` - returns the transform applied to the note texture.
///
/// `base` is the note's vertical offset from the judge line (see `note_render`).
pub fn note_now_transform(n : Note, cx : Ctx, c : CtrlObject, base : Double, incline_sin : Double) -> Mat {
  let ty_now = anim_now(n.object.trans_y, 0.0)
  let incline_val = 1.0 - incline_sin * (base * cx.aspect + ty_now) * RPE_HEIGHT / 2.0 / 360.0
  let mut tr = object_translation(n.object, cx.aspect)
  let pos_factor = match anim_now_opt(c.pos) {
    Some(v) => v
    None => 1.0
  }
  tr = if kind_is_hold(n.kind) {
    vec2(tr.x, tr.y)
  } else {
    vec2(tr.x * incline_val * pos_factor, tr.y)
  }
  tr = vec2(tr.x, tr.y + base)
  let size = match anim_now_opt(c.size) {
    Some(v) => v
    None => 1.0
  }
  let base_scale = object_scale(n.object)
  let scale = if cx.uniform_scale {
    vec2(base_scale.x * size, base_scale.y * size)
  } else {
    vec2(base_scale.x * size, 1.0)
  }
  let rot = anim_now(n.object.rotation, 0.0)
  mat_append_translation(mat_append_scale(mat_rotation(rot * 3.141592653589793 / 180.0), scale), tr)
}

/// `Note::dead()`
pub fn note_dead(n : Note) -> Bool {
  let judged = match n.judge {
    Judged => true
    _ => false
  }
  (!kind_is_hold(n.kind) || judged) && object_dead(n.object)
}

/// Mark a note as judged (phira mutates `note.judge` during play).
pub fn note_set_judge(n : Note, s : JudgeStatus) -> Unit {
  n.judge = s
}

/// Current judge status.
pub fn note_judge(n : Note) -> JudgeStatus {
  n.judge
}

/// Computed per-frame draw state for one note (what the host rasterises).
///
/// The transform is the full affine matrix (`a,b,c,d,tx,ty`) that phira would
/// hand to the GPU, so a Canvas `setTransform(a,b,c,d,e,f)` is exact.
pub struct NoteDraw {
  visible : Bool
  /// 0 = hold, 1 = drag, 2 = click, 3 = flick
  order : Int
  is_hold : Bool
  /// note kind as an int: 0 click, 1 hold, 2 drag, 3 flick (phira `NoteKind`)
  kind : Int
  alpha : Double
  /// half-size multiplier applied to the note texture (`res.note_width`)
  size : Double
  mat_a : Double
  mat_b : Double
  mat_c : Double
  mat_d : Double
  mat_tx : Double
  mat_ty : Double
  /// hold body bottom / top in the note's local space
  hold_bottom : Double
  hold_top : Double
  /// true when the hold head should still be drawn
  hold_head : Bool
  /// true for notes drawn with the y-flipped model (below the line)
  below : Bool
}

fn kind_int(k : NoteKind) -> Int {
  match k {
    Click => 0
    Hold(_, _) => 1
    Drag => 2
    Flick => 3
  }
}

fn hidden_draw(order : Int, is_hold : Bool, kind : Int, below : Bool) -> NoteDraw {
  {
    visible: false,
    order: order,
    is_hold: is_hold,
    kind: kind,
    alpha: 0.0,
    size: 0.0,
    mat_a: 1.0,
    mat_b: 0.0,
    mat_c: 0.0,
    mat_d: 1.0,
    mat_tx: 0.0,
    mat_ty: 0.0,
    hold_bottom: 0.0,
    hold_top: 0.0,
    hold_head: false,
    below: below,
  }
}

/// `Note::render` - computes the exact draw state phira would pass to the GPU.
///
/// `below` selects phira's y-flipped model matrix (notes rendered under the line).
/// Returns `visible = false` where phira would cull, so the host does no timing math.
pub fn note_render(n : Note, cx : Ctx, config : RenderCfg, below : Bool) -> NoteDraw {
  let order = kind_order(n.kind)
  let is_hold = kind_is_hold(n.kind)
  let kind = kind_int(n.kind)
  let judged = match n.judge {
    Judged => true
    _ => false
  }
  if judged && !is_hold {
    return hidden_draw(order, is_hold, kind, below)
  }
  let c = ctrl_new()
  note_init_ctrl(n, c, config.line_height)
  let ctrl_alpha = match anim_now_opt(c.alpha) {
    Some(v) => v
    None => 1.0
  }
  let a = object_alpha(n.object) * cx.alpha * ctrl_alpha
  let ctrl_y = match anim_now_opt(c.y) {
    Some(v) => v
    None => 1.0
  }
  let spd = n.speed * ctrl_y
  let line_height = config.line_height / cx.aspect * spd
  let height = n.height / cx.aspect * spd
  let base = height - line_height
  if base > config.cull_above || -base > config.cull_above {
    return hidden_draw(order, is_hold, kind, below)
  }
  let cover_base = if !config.hold_partial_cover {
    height - line_height
  } else {
    match n.kind {
      Hold(_, end_height) => end_height / cx.aspect * spd - line_height
      _ => height - line_height
    }
  }
  if !config.draw_below &&
    (((cx.time - FADEOUT_TIME >= n.time ||
      (n.fake && cx.time >= n.time)) &&
      !is_hold) ||
    (n.time > cx.time && cover_base <= -0.001)) {
    return hidden_draw(order, is_hold, kind, below)
  }
  // phira: alpha = (note.time - time).min(0) / FADEOUT_TIME + 1
  let fade_raw = if n.time - cx.time < 0.0 {
    n.time - cx.time
  } else {
    0.0
  }
  let fade = fade_raw / FADEOUT_TIME + 1.0
  let a2 = if n.fake && cx.time >= n.time { 0.0 } else { a * fade }
  let size = cx.note_width
  if is_hold {
    let (end_time, end_height) = match n.kind {
      Hold(et, eh) => (et, eh)
      _ => (n.time, n.height)
    }
    if cx.time >= end_time {
      return hidden_draw(order, is_hold, kind, below)
    }
    let m0 = note_now_transform(n, cx, c, 0.0, config.incline_sin)
    let m = if below { mat_pre_flip_y(m0) } else { m0 }
    let hold_a = if judged { a * 0.5 } else { a }
    let end_h = end_height / cx.aspect * spd
    let h = if n.time <= cx.time { line_height } else { height }
    {
      visible: true,
      order: order,
      is_hold: true,
      kind: kind,
      alpha: hold_a,
      size: size,
      mat_a: m.a,
      mat_b: m.b,
      mat_c: m.c,
      mat_d: m.d,
      mat_tx: m.tx,
      mat_ty: m.ty,
      hold_bottom: h - line_height,
      hold_top: end_h - line_height,
      hold_head: cx.time < n.time,
      below: below,
    }
  } else {
    let m0 = note_now_transform(n, cx, c, base, config.incline_sin)
    let m = if below { mat_pre_flip_y(m0) } else { m0 }
    // object scale is already inside the matrix; `size` covers `res.note_width`.
    {
      visible: true,
      order: order,
      is_hold: false,
      kind: kind,
      alpha: a2,
      size: size,
      mat_a: m.a,
      mat_b: m.b,
      mat_c: m.c,
      mat_d: m.d,
      mat_tx: m.tx,
      mat_ty: m.ty,
      hold_bottom: 0.0,
      hold_top: 0.0,
      hold_head: false,
      below: below,
    }
  }
}
