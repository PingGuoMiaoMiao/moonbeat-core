///|
/// One-to-one port of phira `prpr/src/core/object.rs` (GPL-3.0-only).
/// Describes an object's local coordinate system animation in its parent system.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.

/// Object local transform: alpha / scale / rotation(deg) / translation, all animated.
pub struct Object {
  alpha : AnimFloat
  scale_x : AnimFloat
  scale_y : AnimFloat
  rotation : AnimFloat
  trans_x : AnimFloat
  trans_y : AnimFloat
}

/// Whether every channel is a default (empty) animation.
pub fn object_is_default(o : Object) -> Bool {
  is_empty(o.alpha) && is_empty(o.scale_x) && is_empty(o.scale_y) &&
  is_empty(o.rotation) && is_empty(o.trans_x) && is_empty(o.trans_y)
}

fn is_empty(a : AnimFloat) -> Bool { anim_now_opt(a) == None }

/// Advance all channels to a time.
pub fn object_set_time(o : Object, time : Double) -> Unit {
  anim_set_time(o.alpha, time)
  anim_set_time(o.scale_x, time)
  anim_set_time(o.scale_y, time)
  anim_set_time(o.rotation, time)
  anim_set_time(o.trans_x, time)
  anim_set_time(o.trans_y, time)
}

/// Whether all channels are past their keyframes.
pub fn object_dead(o : Object) -> Bool {
  anim_dead(o.alpha) && anim_dead(o.scale_x) && anim_dead(o.scale_y) &&
  anim_dead(o.rotation) && anim_dead(o.trans_x) && anim_dead(o.trans_y)
}

/// Current rotation matrix (degrees -> radians), returned as cos/sin.
pub fn object_rot_cos_sin(o : Object) -> (Double, Double) {
  let deg = anim_now(o.rotation, 0.0)
  let rad = deg * 3.141592653589793 / 180.0
  (@math.cos(rad), @math.sin(rad))
}

/// Current translation, with y divided by aspect_ratio (phira now_translation).
pub fn object_translation(o : Object, aspect : Double) -> Vec2 {
  vec2(
    anim_now(o.trans_x, 0.0),
    anim_now(o.trans_y, 0.0) / aspect,
  )
}

/// Current alpha, clamped to >= 0, default 1.
pub fn object_alpha(o : Object) -> Double {
  let a = anim_now(o.alpha, 1.0)
  if a < 0.0 { 0.0 } else { a }
}

/// Current scale (defaults 1,1).
pub fn object_scale(o : Object) -> Vec2 {
  vec2(anim_now(o.scale_x, 1.0), anim_now(o.scale_y, 1.0))
}

/// ctrl object: per-note controller (alpha / size / pos / y).
pub struct CtrlObject {
  alpha : AnimFloat
  size : AnimFloat
  pos : AnimFloat
  y : AnimFloat
}

/// phira CtrlObject::set_height - feed a height value as time into all channels.
pub fn ctrl_set_height(c : CtrlObject, height : Double) -> Unit {
  anim_set_time(c.alpha, height)
  anim_set_time(c.size, height)
  anim_set_time(c.pos, height)
  anim_set_time(c.y, height)
}


/// Construct a default Object (all channels empty animations).
pub fn object_new() -> Object {
  {
    alpha: anim_empty(),
    scale_x: anim_empty(),
    scale_y: anim_empty(),
    rotation: anim_empty(),
    trans_x: anim_empty(),
    trans_y: anim_empty(),
  }
}

/// Construct a CtrlObject with default channels.
pub fn ctrl_new() -> CtrlObject {
  { alpha: anim_empty(), size: anim_empty(), pos: anim_empty(), y: anim_empty() }
}
