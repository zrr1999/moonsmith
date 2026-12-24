///|
pub fn render_checks(
  input : @contracts.CheckCase,
  assessment : @contracts.Assessment,
  verdict : @contracts.Verdict,
) -> String {
  let lines = [
    "# MoonSmith static checks",
    "",
    "Case: `\{input.id}`. Expected acceptance: \{input.expect_accept}.",
    "Verdict: `\{@debug.to_string(verdict)}`. Complete: \{assessment.is_complete()}.",
    "",
    "| Oracle | Configuration | Check |",
    "| --- | --- | --- |",
  ]
  for result in assessment.results() {
    lines.push(
      "| \{result.oracle} | \{result.configuration} | \{@debug.to_string(result.outcome)} |",
    )
  }
  lines.push("")
  lines.push(
    "Static checks only. No program was run. A finding does not establish a compiler defect.",
  )
  lines.join("\n") + "\n"
}
