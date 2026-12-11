///| Tests for the phira judge port: windows + scoring formula.

fn jclose(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) < 0.00001
}

fn is_j(j : @port.Judgement, s : String) -> Bool {
  match j {
    Perfect => s == "P"
    Good => s == "G"
    Bad => s == "B"
    Miss => s == "M"
  }
}

test "judge: click windows match phira constants" {
  assert_true(is_j(@port.judge_click(0.05), "P"))
  assert_true(is_j(@port.judge_click(0.08), "P"))
  assert_true(is_j(@port.judge_click(0.12), "G"))
  assert_true(is_j(@port.judge_click(0.16), "G"))
  assert_true(is_j(@port.judge_click(0.20), "B"))
}

test "judge: auto miss past LIMIT_BAD" {
  assert_true(match @port.judge_auto(0.21) {
    None => true
    Some(_) => false
  })
  assert_true(is_j(match @port.judge_auto(0.23) {
    Some(v) => v
    None => @port.judgement_perfect()
  }, "M"))
}

test "judge: touch early offset" {
  // dt = -0.1 -> (-0.1+0.07).min(0).abs() = 0.03
  assert_true(jclose(@port.judge_dt_touch(-0.1), 0.03))
  assert_true(jclose(@port.judge_dt_touch(0.1), 0.1))
}

test "judge: accuracy uses 0.65 good (phira)" {
  let ji = @port.judge_new(10)
  for _i in 0..<5 { @port.judge_commit(ji, @port.judgement_perfect(), 0.0) }
  for _i in 0..<5 { @port.judge_commit(ji, @port.judgement_good(), 0.1) }
  // acc = (5 + 5*0.65)/10 = 0.825
  assert_true(jclose(@port.judge_accuracy(ji), 0.825))
}

test "judge: all perfect => 1000000" {
  let ji = @port.judge_new(5)
  for _i in 0..<5 { @port.judge_commit(ji, @port.judgement_perfect(), 0.0) }
  assert_eq(@port.judge_score(ji), 1000000)
}

test "judge: score formula 0.9acc + 0.1combo" {
  let ji = @port.judge_new(10)
  for _i in 0..<10 { @port.judge_commit(ji, @port.judgement_good(), 0.1) }
  // acc=0.65, maxCombo=10, ratio=1 => (0.9*0.65+0.1*1)*1e6 = 685000
  assert_eq(@port.judge_score(ji), 685000)
}

test "judge: combo resets on bad" {
  let ji = @port.judge_new(5)
  @port.judge_commit(ji, @port.judgement_perfect(), 0.0)
  @port.judge_commit(ji, @port.judgement_perfect(), 0.0)
  @port.judge_commit(ji, @port.judgement_bad(), 0.2)
  assert_eq(@port.judge_combo(ji), 0)
  assert_eq(@port.judge_max_combo(ji), 2)
}
