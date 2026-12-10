test "beat_to_seconds: one tick at 240 bpm" {
  // 1.875 / 240 = 0.0078125
  assert_eq(@time.beat_to_seconds(1.0, 240.0), 0.0078125)
}

test "beat_to_seconds: four ticks at 120 bpm" {
  // 4 * 1.875 / 120 = 0.0625
  assert_eq(@time.beat_to_seconds(4.0, 120.0), 0.0625)
}

test "apply_offset: positive" {
  assert_eq(@time.apply_offset(1.0, 0.5), 1.5)
}

test "apply_offset: negative" {
  assert_eq(@time.apply_offset(1.0, -0.25), 0.75)
}
