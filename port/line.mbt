///|
/// One-to-one port of phira `prpr/src/core/line.rs` (GPL-3.0-only) - geometry part.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// phira's judge-line reference length (res.info.line_length).
pub const LINE_LENGTH : Double = 4.0

/// Attach UI slot of a judge line (RPE `attachUI`).
pub const UI_NONE : Int = 0

/// A judge line with its notes.
pub struct JudgeLine {
  object : Object
  ctrl_obj : CtrlObject
  /// Integral of line speed: the `y` of notes attached to this line.
  height : AnimFloat
  /// Incline in degrees (RPE `inclineEvents`).
  incline : AnimFloat
  /// When set, the line color overrides the judgement-line color.
  color : Anim[Clr]
  notes : Array[Note]
  parent : Int?
  rot_with_parent : Bool
  z_index : Int
  show_below : Bool
  attach_ui : Int
}

/// Construct an empty judge line.
pub fn line_new() -> JudgeLine {
  {
    object: object_new(),
    ctrl_obj: ctrl_new(),
    height: anim_empty(),
    incline: anim_empty(),
    color: anim_empty(),
    notes: [],
    parent: None,
    rot_with_parent: false,
    z_index: 0,
    show_below: false,
    attach_ui: UI_NONE,
  }
}

/// `JudgeLine::fetch_rot` - accumulated rotation, honouring `rot_with_parent`.
pub fn line_fetch_rot(l : JudgeLine, lines : Array[JudgeLine]) -> Double {
  let mut rot = anim_now(l.object.rotation, 0.0)
  if l.rot_with_parent {
    match l.parent {
      Some(p) => rot = rot + line_fetch_rot(lines[p], lines)
      None => ()
    }
  }
  rot
}

/// `JudgeLine::fetch_pos` - accumulated translation, honouring parent rotation.
pub fn line_fetch_pos(l : JudgeLine, lines : Array[JudgeLine], aspect : Double) -> Vec2 {
  match l.parent {
    Some(p) => {
      let parent = lines[p]
      let pt = line_fetch_pos(parent, lines, aspect)
      let rad = line_fetch_rot(parent, lines) * 3.141592653589793 / 180.0
      let t = object_translation(l.object, aspect)
      let cs = @math.cos(rad)
      let sn = @math.sin(rad)
      vec2(pt.x + (cs * t.x - sn * t.y), pt.y + (sn * t.x + cs * t.y))
    }
    None => object_translation(l.object, aspect)
  }
}

/// `JudgeLine::now_transform` - rotate then translate.
pub fn line_now_transform(l : JudgeLine, lines : Array[JudgeLine], aspect : Double) -> Mat {
  let rad = line_fetch_rot(l, lines) * 3.141592653589793 / 180.0
  mat_append_translation(mat_rotation(rad), line_fetch_pos(l, lines, aspect))
}

/// `incline_sin: self.incline.now_opt().map(|it| it.to_radians().sin()).unwrap_or_default()`
pub fn line_incline_sin(l : JudgeLine) -> Double {
  match anim_now_opt(l.incline) {
    Some(v) => @math.sin(v * 3.141592653589793 / 180.0)
    None => 0.0
  }
}

/// `JudgeLine::update` - advance height and note animations to `time`.
pub fn line_set_time(l : JudgeLine, time : Double) -> Unit {
  anim_set_time(l.height, time)
  anim_set_time(l.color, time)
  object_set_time(l.object, time)
  for n in l.notes {
    object_set_time(n.object, time)
  }
}

/// Current line height (`∫ speed dt`).
pub fn line_height(l : JudgeLine) -> Double {
  anim_now(l.height, 0.0)
}

/// Rendered line half-length (`res.info.line_length * settings.line_length_scale`).
pub fn line_half_len(scale : Double, reference_y_axis : Bool, aspect : Double) -> Double {
  if reference_y_axis {
    LINE_LENGTH * scale / aspect
  } else {
    LINE_LENGTH * scale
  }
}

/// Rendered line half-thickness (0.0100 normally, 0.0150 / aspect on the y axis).
pub fn line_half_thickness(reference_y_axis : Bool, aspect : Double) -> Double {
  if reference_y_axis {
    0.0150 / aspect
  } else {
    0.0100
  }
}

/// Whether `a` sorts before `b`, matching phira's `sort_by_key` on
/// `(plain, !above, speed, (height + trans_y) * speed)`.
fn note_before(a : Note, b : Note) -> Bool {
  let pa = note_plain(a)
  let pb = note_plain(b)
  if pa != pb {
    return pa
  }
  if a.above != b.above {
    return !a.above
  }
  if a.speed != b.speed {
    return a.speed < b.speed
  }
  let ka = (a.height + anim_now(a.object.trans_y, 0.0)) * a.speed
  let kb = (b.height + anim_now(b.object.trans_y, 0.0)) * b.speed
  ka < kb
}

/// `JudgeLineCache::new`'s sort step (stable insertion sort keeps it simple).
pub fn line_sort_notes(l : JudgeLine) -> Unit {
  let ns = l.notes
  let n = ns.length()
  let mut i = 1
  while i < n {
    let item = ns[i]
    let mut j = i
    while j > 0 && note_before(item, ns[j - 1]) {
      ns[j] = ns[j - 1]
      j = j - 1
    }
    ns[j] = item
    i = i + 1
  }
}
