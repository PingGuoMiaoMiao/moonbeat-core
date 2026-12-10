fn is_grade(g : @core.Judgement, expect : String) -> Bool {
  match g {
    Perfect => expect == "Perfect"
    Good => expect == "Good"
    Bad => expect == "Bad"
    Miss => expect == "Miss"
  }
}

test "grade: perfect window" {
  assert_true(is_grade(@core.grade(0.05), "Perfect"))
  assert_true(is_grade(@core.grade(-0.08), "Perfect"))
}

test "grade: good / bad / miss windows" {
  assert_true(is_grade(@core.grade(0.12), "Good"))
  assert_true(is_grade(@core.grade(-0.2), "Bad"))
  assert_true(is_grade(@core.grade(0.3), "Miss"))
}

test "apply: combo grows and resets" {
  let s0 = @core.initial_state()
  let s1 = @core.apply(s0, Perfect)
  let s2 = @core.apply(s1, Good)
  assert_eq(s2.combo, 2)
  assert_eq(s2.max_combo, 2)
  let s3 = @core.apply(s2, Miss)
  assert_eq(s3.combo, 0)
  assert_eq(s3.max_combo, 2)
  assert_eq(s3.miss, 1)
}

test "apply: bad breaks combo" {
  let s = @core.apply(@core.apply(@core.initial_state(), Perfect), Bad)
  assert_eq(s.combo, 0)
  assert_eq(s.bad, 1)
}
