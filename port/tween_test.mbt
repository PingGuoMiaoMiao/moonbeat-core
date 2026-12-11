///|
/// Tests for the phira tween port. Verifies the standard easing invariants.

fn close(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) < 0.002
}

test "tween: const and linear" {
  assert_true(close(@port.tween(0, 0.3), 0.0))
  assert_true(close(@port.tween(1, 0.3), 1.0))
  assert_true(close(@port.tween(2, 0.3), 0.3))
}

test "tween: In functions f(0)=0 f(1)=1" {
  for base in 0..<10 {
    let iid = 3 + base * 3
    assert_true(close(@port.tween(iid, 0.0), 0.0))
    assert_true(close(@port.tween(iid, 1.0), 1.0))
  }
}

test "tween: Out = 1 - In(1-x)" {
  for base in 0..<10 {
    let iid = 3 + base * 3
    let oid = iid + 1
    let x = 0.35
    assert_true(close(@port.tween(oid, x), 1.0 - @port.tween(iid, 1.0 - x)))
  }
}

test "tween: InOut symmetry f(1-x)=1-f(x)" {
  for base in 0..<10 {
    let ioid = 5 + base * 3
    let x = 0.2
    assert_true(close(@port.tween(ioid, 1.0 - x), 1.0 - @port.tween(ioid, x)))
  }
}

test "tween: count" {
  assert_eq(@port.tween_count(), 33)
}
