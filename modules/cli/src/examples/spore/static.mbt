///|
fn check_status(run : @app.SporeCheckRun) -> Int32 {
  println(run.summary.stringify())
  match run.verdict {
    Match => 0
    Finding(_) => 2
    Inconclusive(_) => 3
  }
}

///|
async fn static_checks(
  target : @spore_cli.Target,
  args : ArrayView[String],
) -> Int32 {
  let (target, operation) = match args {
    ["with-observer", path, revision, .. rest] =>
      (target.for_checks(observer=(path, revision)), rest)
    _ => (target.for_checks(), args)
  }
  let (inputs, base) = match operation {
    ["cases", directory, base] => (@app.spore_static_cases(directory), base)
    ["sample", first, count, base, .. options] => {
      let version : @model.EvidenceVersion = match options {
        [] | ["spore-evidence-v3"] => EvidenceV3
        ["spore-evidence-v2"] => EvidenceV2
        _ => fail("expected spore-evidence-v2 or spore-evidence-v3")
      }
      let (start, size) = seed_range(first, count)
      (
        Array::makei(size, i => @model.evidence_group(start + i, version~)),
        base,
      )
    }
    ["replay", directory] =>
      return check_status(@app.replay_spore_checks(target, directory))
    _ =>
      fail(
        "expected static [with-observer OBSERVE COMMIT] cases STATIC_DIR OUTPUT, sample SEED COUNT OUTPUT [GENERATOR] or replay CASE",
      )
  }
  let mut status = 0
  for input in inputs {
    let code = check_status(@app.run_spore_checks(target, base, input))
    if code == 2 || status == 0 {
      status = code
    }
  }
  status
}
