///|
/// Compare successful observations using a language-owned observation protocol.
/// Incomplete configurations cannot hide a difference between valid results.
pub fn compare(
  configurations : Array[String],
  observations : Array[@contracts.Observation],
  normalize~ : (String) -> String?,
  prepare~ : (String) -> @contracts.Phase? = _ => Some(Build),
) -> @contracts.Comparison {
  let values = comparable_results(
    configurations,
    observations,
    normalize~,
    prepare~,
  )
  guard !values.is_empty() else { return Incomplete }
  let (other, previous) = values[0]
  for (configuration, value) in values {
    if value != previous {
      return Difference(other, configuration)
    }
  }
  if values.length() == configurations.length() {
    Consistent
  } else {
    Incomplete
  }
}

///|
/// Returns every valid normalized result, including those after the first difference.
pub fn comparable_results(
  configurations : Array[String],
  observations : Array[@contracts.Observation],
  normalize~ : (String) -> String?,
  prepare~ : (String) -> @contracts.Phase? = _ => Some(Build),
) -> Array[(String, String)] {
  guard configurations.length() >= 2 else { return [] }
  for i, configuration in configurations {
    for j = 0; j < i; j = j + 1 {
      guard configurations[j] != configuration else { return [] }
    }
  }
  let values = []
  for configuration in configurations {
    let steps = observations.filter(o => o.configuration == configuration)
    let run = match (prepare(configuration), steps) {
      (None, [run]) => run
      (Some(phase), [a, b]) if phase != Execute => {
        let (pre, run) = if a.phase == Execute { (b, a) } else { (a, b) }
        guard pre.phase == phase && pre.output.status == Exited(0) else {
          continue
        }
        run
      }
      _ => continue
    }
    guard run.phase == Execute && run.output.status == Exited(0) else {
      continue
    }
    guard normalize(run.injected_stdout.unwrap_or(run.output.stdout))
      is Some(value) else {
      continue
    }
    values.push((configuration, value))
  }
  values
}
