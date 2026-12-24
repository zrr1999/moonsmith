///|
fn[T : Eq] compare_optional(a : T?, b : T?) -> @contracts.CheckOutcome {
  match (a, b) {
    (Some(x), Some(y)) => if x == y { Satisfied } else { Violated(Mismatch) }
    _ => Insufficient(MissingObservation)
  }
}

///|
/// Each planned member/checker has one slot, even if it supplied no decision.
pub fn check_assessment(
  expect_accept : Bool,
  decisions : Array[(String, Bool?)],
  signatures~ : Array[(String, String, String?)] = [],
) -> @contracts.Assessment raise {
  guard !decisions.is_empty() else { fail("empty check plan") }
  let results : Array[@contracts.OracleResult] = []
  for i, (configuration, actual) in decisions {
    results.push({
      oracle: "acceptance",
      configuration,
      phase: Check,
      outcome: compare_optional(Some(expect_accept), actual),
    })
    for j = 0; j < i; j = j + 1 {
      let (other, prior) = decisions[j]
      guard other != configuration else {
        fail("duplicate check configuration")
      }
      results.push({
        oracle: "differential:\{other}",
        configuration,
        phase: Check,
        outcome: compare_optional(prior, actual),
      })
    }
  }
  for (configuration, expected, actual) in signatures {
    results.push({
      oracle: "signature",
      configuration,
      phase: Check,
      outcome: compare_optional(Some(expected), actual),
    })
  }
  @contracts.Assessment::new(results)
}
