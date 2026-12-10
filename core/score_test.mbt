test "accuracy: all perfect" {
  let s = @core.initial_state()
  let s2 = @core.apply(s, Perfect)
  let s3 = @core.apply(s2, Perfect)
  assert_eq(@core.accuracy(s3, 2), 1.0)
}

test "accuracy: mixed" {
  // 1 perfect (1.0) + 1 good (0.6) = 1.6 / 2 = 0.8
  let s = @core.apply(@core.apply(@core.initial_state(), Perfect), Good)
  assert_eq(@core.accuracy(s, 2), 0.8)
}

test "accuracy: zero notes safe" {
  assert_eq(@core.accuracy(@core.initial_state(), 0), 0.0)
}

test "score: full combo perfect is 1_000_000" {
  // 0.9*1.0 + 0.1*(2/2) = 1.0
  let s = @core.apply(@core.apply(@core.initial_state(), Perfect), Perfect)
  assert_eq(@core.score(s, 2), 1_000_000)
}

test "score: all miss is 0" {
  let s = @core.apply(@core.initial_state(), Miss)
  assert_eq(@core.score(s, 1), 0)
}
