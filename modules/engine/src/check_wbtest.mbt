///|
test "an agreement on a wrong decision does not satisfy the independent reference" {
  let both = check_assessment(true, [("a", Some(false)), ("b", Some(false))])
  assert_true(both.is_complete())
  @debug.assert_eq(findings(both).map(f => f.oracle), [
    "acceptance", "acceptance",
  ])
  assert_true(both.results().all(r => r.phase == Check))
  let rejected = check_assessment(false, [("a", Some(false))])
  @debug.assert_eq(summarize(rejected), Match)
  let signature = check_assessment(true, [("a", Some(true))], signatures=[
    ("a:x", "Int", Some("Bool")),
  ])
  @debug.assert_eq(findings(signature)[0].oracle, "signature")
}

///|
test "a failed check cannot hide a different pair or satisfy expected rejection" {
  let mixed = check_assessment(false, [
    ("a", Some(true)),
    ("b", None),
    ("c", Some(false)),
  ])
  assert_false(mixed.is_complete())
  @debug.assert_eq(
    findings(mixed).map(f => (f.oracle, f.fingerprint.configuration)),
    [("acceptance", "a"), ("differential:a", "c")],
  )
  assert_true(summarize(mixed) is Finding(_))
  assert_true(
    summarize(check_assessment(false, [("bad", None)])) is Inconclusive(_),
  )
  assert_true(
    summarize(
      check_assessment(true, [("a", Some(true))], signatures=[
        ("a:x", "Int", None),
      ]),
    )
    is Inconclusive(_),
  )
  for plan in [[], [("a", Some(true)), ("a", Some(false))]] {
    let result = Some(check_assessment(true, plan)) catch { _ => None }
    assert_true(result is None)
  }
}
