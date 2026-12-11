///|
/// One-to-one port of phira's `Matrix` usage (`nalgebra::Matrix3<f32>`, GPL-3.0-only).
/// phira stores a 3x3 homogeneous matrix and applies it as `M * (x, y, 1)`.
/// We keep the same layout so `append_*` calls translate one-to-one.
/// Source: TeamFlos/phira commit 36d2669e2e3a2c17dba21bf7d1f868d00b1052ce.
///
/// Column layout (nalgebra is column-major):
///   | a  c  tx |
///   | b  d  ty |
///   | 0  0  1  |
pub struct Mat {
  a : Double
  b : Double
  c : Double
  d : Double
  tx : Double
  ty : Double
}

/// Identity matrix.
pub fn mat_identity() -> Mat {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty: 0.0 }
}

/// `Rotation2::new(rad)` as a homogeneous matrix.
pub fn mat_rotation(rad : Double) -> Mat {
  let cs = @math.cos(rad)
  let sn = @math.sin(rad)
  { a: cs, b: sn, c: -sn, d: cs, tx: 0.0, ty: 0.0 }
}

/// `Matrix::new_translation(&v)`.
pub fn mat_translation(v : Vec2) -> Mat {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: v.x, ty: v.y }
}

/// `m1 * m2` (apply m2 first, then m1).
pub fn mat_mul(m1 : Mat, m2 : Mat) -> Mat {
  {
    a: m1.a * m2.a + m1.c * m2.b,
    b: m1.b * m2.a + m1.d * m2.b,
    c: m1.a * m2.c + m1.c * m2.d,
    d: m1.b * m2.c + m1.d * m2.d,
    tx: m1.a * m2.tx + m1.c * m2.ty + m1.tx,
    ty: m1.b * m2.tx + m1.d * m2.ty + m1.ty,
  }
}

/// `append_nonuniform_scaling(&scale)` == `m * diag(sx, sy, 1)`.
pub fn mat_append_scale(m : Mat, s : Vec2) -> Mat {
  {
    a: m.a * s.x,
    b: m.b * s.x,
    c: m.c * s.y,
    d: m.d * s.y,
    tx: m.tx,
    ty: m.ty,
  }
}

/// `append_translation(&t)` == `m * new_translation(t)`.
pub fn mat_append_translation(m : Mat, t : Vec2) -> Mat {
  { a: m.a, b: m.b, c: m.c, d: m.d, tx: m.tx + t.x, ty: m.ty + t.y }
}

/// Apply the matrix to a point: `M * (x, y, 1)`.
pub fn mat_apply(m : Mat, p : Vec2) -> Vec2 {
  { x: m.a * p.x + m.c * p.y + m.tx, y: m.b * p.x + m.d * p.y + m.ty }
}

/// `try_inverse()` for an affine 2D matrix (`nalgebra` 3x3 inverse restricted to
/// the top-left 2x2 plus translation). Returns `None` on a singular matrix.
pub fn mat_inverse(m : Mat) -> Mat? {
  let det = m.a * m.d - m.b * m.c
  if det == 0.0 {
    return None
  }
  let ia = m.d / det
  let ib = -m.b / det
  let ic = -m.c / det
  let id = m.a / det
  Some({
    a: ia,
    b: ib,
    c: ic,
    d: id,
    tx: -(ia * m.tx + ic * m.ty),
    ty: -(ib * m.tx + id * m.ty),
  })
}

/// Flip the x axis (`append_nonuniform_scaling(&Vector::new(-1., 1.))`).
pub fn mat_flip_x(m : Mat) -> Mat {
  mat_append_scale(m, vec2(-1.0, 1.0))
}

/// Flip the y axis (`append_nonuniform_scaling(&Vector::new(1., -1.))`).
pub fn mat_flip_y(m : Mat) -> Mat {
  mat_append_scale(m, vec2(1.0, -1.0))
}

/// Pre-multiply a y-flip: `scale(1,-1) * m`, i.e. phira's
/// `with_model(identity.append_nonuniform_scaling(1,-1))` around the line origin.
/// This mirrors the position too, unlike `mat_flip_y`.
pub fn mat_pre_flip_y(m : Mat) -> Mat {
  { a: m.a, b: -m.b, c: m.c, d: -m.d, tx: m.tx, ty: -m.ty }
}
