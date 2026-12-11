///|
/// One-to-one port of phira `prpr/src/core/anim.rs` + `Tweenable` from `tween.rs`.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce (GPL-3.0-only).
/// Keyframe animation: cursor-based interval lookup, tween interpolation using
/// the FIRST keyframe's tween, and a `next` chain that adds animations.
/// Note: MoonBit here disallows generic-function self-recursion, so `next` chains
/// are walked with explicit loops (semantics identical to phira's recursion).

/// A value that can be linearly interpolated and added (phira `Tweenable` trait).
pub trait Tweenable {
  tween(Self, Self, Double) -> Self
  add(Self, Self) -> Self
}

pub impl Tweenable for Double with tween(x, y, t) { x + (y - x) * t }
pub impl Tweenable for Double with add(x, y) { x + y }

/// 2D vector (phira uses macroquad Vec2).
pub struct Vec2 {
  x : Double
  y : Double
}

pub fn vec2(x : Double, y : Double) -> Vec2 { { x: x, y: y } }

pub impl Tweenable for Vec2 with tween(x, y, t) {
  vec2(x.x + (y.x - x.x) * t, x.y + (y.y - x.y) * t)
}

pub impl Tweenable for Vec2 with add(x, y) {
  vec2(x.x + y.x, x.y + y.y)
}

pub extend Vec2 with Tweenable::{add, tween}

/// RGBA color (phira uses macroquad Color with 0..1 components).
pub struct Clr {
  r : Double
  g : Double
  b : Double
  a : Double
}

pub fn clr(r : Double, g : Double, b : Double, a : Double) -> Clr {
  { r: r, g: g, b: b, a: a }
}

pub impl Tweenable for Clr with tween(x, y, t) {
  clr(
    x.r + (y.r - x.r) * t,
    x.g + (y.g - x.g) * t,
    x.b + (y.b - x.b) * t,
    x.a + (y.a - x.a) * t,
  )
}

pub impl Tweenable for Clr with add(x, y) {
  clr(x.r + y.r, x.g + y.g, x.b + y.b, x.a + y.a)
}

pub extend Clr with Tweenable::{add, tween}

/// A single keyframe: at `time`, value is `value`; the tween to the NEXT
/// keyframe uses `tween` (phira: tween of kf1 drives interval [kf1,kf2]).
pub struct Keyframe[T] {
  time : Double
  value : T
  tween : Int
  /// `ClampedTween` lower bound (phira `ClampedTween::new(tween, left..right)`).
  cl : Double
  /// `ClampedTween` upper bound. `cl = 0, cr = 1` means "no clamp".
  cr : Double
}

/// phira `Anim<T>`: keyframes + mutable cursor + optional chained `next`.
pub struct Anim[T] {
  mut time : Double
  keyframes : Array[Keyframe[T]]
  mut cursor : Int
  mut next : Anim[T]?
}

/// Construct a keyframe (helps cross-file type inference for the generic struct).
pub fn[T] kf(time : Double, value : T, tween : Int) -> Keyframe[T] {
  { time: time, value: value, tween: tween, cl: 0.0, cr: 1.0 }
}

/// Keyframe whose tween is clamped to `[left, right]` (phira `ClampedTween`).
pub fn[T] kf_clamped(time : Double, value : T, tween : Int, left : Double, right : Double) -> Keyframe[T] {
  { time: time, value: value, tween: tween, cl: left, cr: right }
}

/// Create from keyframes (phira asserts non-empty).
pub fn[T] anim_make(keyframes : Array[Keyframe[T]]) -> Anim[T] {
  { time: 0.0, keyframes: keyframes, cursor: 0, next: None }
}

/// A fixed-value animation (one keyframe at t=0).
pub fn[T] anim_fixed(value : T) -> Anim[T] {
  anim_make([{ time: 0.0, value: value, tween: 2, cl: 0.0, cr: 1.0 }])
}

/// Empty animation (phira `default()`).
pub fn[T] anim_empty() -> Anim[T] {
  { time: 0.0, keyframes: [], cursor: 0, next: None }
}

/// Advance cursor of ONE anim for a new time (no next-chain recursion).
fn[T] anim_cursor_set_time(a : Anim[T], time : Double) -> Unit {
  a.time = time
  if a.keyframes.length() == 0 { return }
  while a.cursor + 1 < a.keyframes.length() && a.keyframes[a.cursor + 1].time <= time {
    a.cursor += 1
  }
  while a.cursor > 0 && a.keyframes[a.cursor].time > time {
    a.cursor -= 1
  }
}

/// phira `set_time`: advance this anim and every anim in the `next` chain.
pub fn[T] anim_set_time(a : Anim[T], time : Double) -> Unit {
  anim_cursor_set_time(a, time)
  let mut cur = a.next
  while cur is Some(n) {
    anim_cursor_set_time(n, time)
    cur = n.next
  }
}

/// Value of ONE anim at current time, or None if no keyframes (phira `now_opt_inner`).
fn[T : Tweenable] anim_now_opt_inner(a : Anim[T]) -> T? {
  let n = a.keyframes.length()
  if n == 0 { return None }
  if a.cursor == n - 1 {
    Some(a.keyframes[a.cursor].value)
  } else {
    let kf1 = a.keyframes[a.cursor]
    let kf2 = a.keyframes[a.cursor + 1]
    let denom = kf2.time - kf1.time
    let t = if denom == 0.0 { 0.0 } else { (a.time - kf1.time) / denom }
    // phira `ClampedTween`: remap t into [cl, cr] before easing.
    let span = kf1.cr - kf1.cl
    let t2 = if span <= 0.0 {
      0.0
    } else {
      let x = (t - kf1.cl) / span
      if x < 0.0 {
        0.0
      } else if x > 1.0 {
        1.0
      } else {
        x
      }
    }
    let eased = tween(kf1.tween, t2)
    Some(T::tween(kf1.value, kf2.value, eased))
  }
}

/// phira `now_opt`: this anim's value plus the sum of all `next` chains.
pub fn[T : Tweenable] anim_now_opt(a : Anim[T]) -> T? {
  match anim_now_opt_inner(a) {
    None => None
    Some(v0) => {
      let mut acc = v0
      let mut cur = a.next
      while cur is Some(n) {
        match anim_now_opt_inner(n) {
          Some(nv) => acc = T::add(acc, nv)
          None => ()
        }
        cur = n.next
      }
      Some(acc)
    }
  }
}

/// Value with a default fallback (phira `now`).
pub fn[T : Tweenable] anim_now(a : Anim[T], default : T) -> T {
  match anim_now_opt(a) {
    Some(v) => v
    None => default
  }
}

/// Whether all keyframes are behind current time (phira `dead`).
pub fn[T] anim_dead(a : Anim[T]) -> Bool {
  a.cursor + 1 >= a.keyframes.length()
}

pub type AnimFloat = Anim[Double]

/// AnimVector: two AnimFloat components (phira `AnimVector`).
struct AnimVector {
  x : AnimFloat
  y : AnimFloat
}

pub fn animvec_fixed(v : Vec2) -> AnimVector {
  { x: anim_fixed(v.x), y: anim_fixed(v.y) }
}

pub fn animvec_set_time(a : AnimVector, time : Double) -> Unit {
  anim_set_time(a.x, time)
  anim_set_time(a.y, time)
}

pub fn animvec_now(a : AnimVector) -> Vec2 {
  vec2(anim_now(a.x, 0.0), anim_now(a.y, 0.0))
}

pub fn animvec_now_with_def(a : AnimVector, dx : Double, dy : Double) -> Vec2 {
  vec2(anim_now(a.x, dx), anim_now(a.y, dy))
}

/// Number of keyframes (`keyframes.len()`).
pub fn[T] anim_len(a : Anim[T]) -> Int {
  a.keyframes.length()
}

/// Link anims so their values **add** (`Anim::chain`): returns the head anim.
pub fn[T] anim_chain(list : Array[Anim[T]]) -> Anim[T] {
  if list.length() == 0 {
    return anim_empty()
  }
  let mut i = list.length() - 1
  while i > 0 {
    list[i - 1].next = Some(list[i])
    i = i - 1
  }
  list[0]
}

/// Whether the animation has no keyframes (`Anim::default()`).
pub fn[T] anim_is_default(a : Anim[T]) -> Bool {
  a.keyframes.length() == 0
}

/// Keyframe times of an anim, for speed integration sample points.
pub fn[T] anim_times(a : Anim[T]) -> Array[Double] {
  let out : Array[Double] = []
  for k in a.keyframes {
    out.push(k.time)
  }
  out
}
