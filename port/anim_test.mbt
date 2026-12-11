///|
/// Tests for the phira Anim<T> port.

fn close2(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) < 0.0001
}

test "anim: fixed value" {
  let a : @port.AnimFloat = @port.anim_fixed(5.0)
  assert_true(close2(@port.anim_now(a, 0.0), 5.0))
}

test "anim: linear interpolation between keyframes" {
  // keyframes: (0s, 0), (2s, 10), tween = linear(2)
  let kfs = [
    @port.kf(0.0, 0.0, 2),
    @port.kf(2.0, 10.0, 2),
  ]
  let a : @port.AnimFloat = @port.anim_make(kfs)
  @port.anim_set_time(a, 1.0)
  assert_true(close2(@port.anim_now(a, 0.0), 5.0))
  @port.anim_set_time(a, 0.5)
  assert_true(close2(@port.anim_now(a, 0.0), 2.5))
}

test "anim: uses FIRST keyframe's tween (quad In = t^2)" {
  let kfs = [
    @port.kf(0.0, 0.0, 6),  // quad In (id 6 = 3+3*1)
    @port.kf(2.0, 100.0, 2),
  ]
  let a : @port.AnimFloat = @port.anim_make(kfs)
  @port.anim_set_time(a, 1.0)  // t = 0.5, quad In = 0.25 -> value 25
  assert_true(close2(@port.anim_now(a, 0.0), 25.0))
}

test "anim: cursor advances and clamps" {
  let kfs = [
    @port.kf(0.0, 0.0, 2),
    @port.kf(1.0, 10.0, 2),
    @port.kf(2.0, 20.0, 2),
  ]
  let a : @port.AnimFloat = @port.anim_make(kfs)
  @port.anim_set_time(a, 1.5)
  assert_true(close2(@port.anim_now(a, 0.0), 15.0))
  @port.anim_set_time(a, 5.0)
  assert_true(close2(@port.anim_now(a, 0.0), 20.0))
  @port.anim_set_time(a, 0.0)
  assert_true(close2(@port.anim_now(a, 0.0), 0.0))
}

test "anim: empty returns default" {
  let a : @port.AnimFloat = @port.anim_empty()
  assert_true(close2(@port.anim_now(a, 7.0), 7.0))
}

test "anim: Vec2 tween" {
  let kfs = [
    @port.kf(0.0, @port.vec2(0.0, 0.0), 2),
    @port.kf(1.0, @port.vec2(10.0, 20.0), 2),
  ]
  let a : @port.Anim[@port.Vec2] = @port.anim_make(kfs)
  @port.anim_set_time(a, 0.5)
  let v = @port.anim_now(a, @port.vec2(-1.0, -1.0))
  assert_true(close2(v.x, 5.0))
  assert_true(close2(v.y, 10.0))
}
