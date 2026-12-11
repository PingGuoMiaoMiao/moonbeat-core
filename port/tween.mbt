///|
/// One-to-one port of phira `prpr/src/core/tween.rs` (GPL-3.0-only).
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.
/// TweenId 0 = const 0, 1 = const 1, 2 = linear,
/// 3..=32 = {sine,quad,cubic,quart,quint,expo,circ,back,elastic,bounce} x {In,Out,InOut}.

const PI : Double = 3.141592653589793

fn sine(x : Double) -> Double { 1.0 - @math.cos(x * PI / 2.0) }
fn quad(x : Double) -> Double { x * x }
fn cubic(x : Double) -> Double { x * x * x }
fn quart(x : Double) -> Double { x * x * x * x }
fn quint(x : Double) -> Double { x * x * x * x * x }
fn expo(x : Double) -> Double { @math.pow(2.0, 10.0 * (x - 1.0)) }
fn circ(x : Double) -> Double { 1.0 - (1.0 - x * x).sqrt() }

fn back(x : Double) -> Double {
  let c1 = 1.70158
  let c3 = c1 + 1.0
  (c3 * x - c1) * x * x
}

fn elastic(x : Double) -> Double {
  let c4 = (2.0 * PI) / 3.0
  -(@math.pow(2.0, 10.0 * x - 10.0) * @math.sin((x * 10.0 - 10.75) * c4))
}

fn bounce_in(x : Double) -> Double {
  let n1 = 7.5625
  let d1 = 2.75
  let y = 1.0 - x
  let b = if y < 1.0 / d1 {
    n1 * y * y
  } else if y < 2.0 / d1 {
    n1 * (y - 1.5 / d1) * (y - 1.5 / d1) + 0.75
  } else if y < 2.5 / d1 {
    n1 * (y - 2.25 / d1) * (y - 2.25 / d1) + 0.9375
  } else {
    n1 * (y - 2.625 / d1) * (y - 2.625 / d1) + 0.984375
  }
  1.0 - b
}

// out = 1 - in(1-x); inout = in(2x)/2 or 1 - in(2-2x)/2
fn out(f : (Double) -> Double, x : Double) -> Double { 1.0 - f(1.0 - x) }
fn inout(f : (Double) -> Double, x : Double) -> Double {
  let x2 = x * 2.0
  if x2 < 1.0 { f(x2) / 2.0 } else { 1.0 - f(2.0 - x2) / 2.0 }
}

/// Apply a TweenId (0..32) to normalized progress t in [0,1].
pub fn tween(id : Int, t : Double) -> Double {
  if id == 0 { return 0.0 }
  if id == 1 { return 1.0 }
  if id == 2 { return t }
  let base : Int = (id - 3) / 3
  let variant : Int = (id - 3) % 3
  let f : (Double) -> Double = match base {
    0 => sine
    1 => quad
    2 => cubic
    3 => quart
    4 => quint
    5 => expo
    6 => circ
    7 => back
    8 => elastic
    _ => bounce_in
  }
  match variant {
    0 => f(t)
    1 => out(f, t)
    _ => inout(f, t)
  }
}

/// Number of tween functions (phira has 33).
pub fn tween_count() -> Int { 33 }
