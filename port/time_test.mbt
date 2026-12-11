///| Tests for the phira TimeManager port.

fn close3(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) < 0.00001
}

test "time: now scales elapsed by speed" {
  let tm = @port.time_new(2.0, false, 10.0)
  assert_true(close3(@port.time_now(tm, 13.0), 6.0)) // (13-10)*2
}

test "time: pause freezes, resume shifts origin" {
  let tm = @port.time_new(1.0, false, 0.0)
  @port.time_pause(tm, 5.0)
  assert_true(@port.time_paused(tm))
  assert_true(close3(@port.time_now(tm, 100.0), 5.0)) // frozen at pause point
  @port.time_resume(tm, 8.0)
  assert_true(@port.time_paused(tm) == false)
  assert_true(close3(@port.time_now(tm, 10.0), 7.0)) // 5 + (10-8)
}

test "time: reset and seek" {
  let tm = @port.time_new(1.0, false, 0.0)
  @port.time_seek_to(tm, 3.0, 10.0)
  assert_true(close3(@port.time_now(tm, 10.0), 3.0)) // at seek moment, now == pos
  assert_true(close3(@port.time_now(tm, 13.0), 6.0)) // 3 seconds later
}
