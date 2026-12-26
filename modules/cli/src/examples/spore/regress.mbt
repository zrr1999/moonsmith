///|
fn expectation(metadata : String) -> (@model.Ty, String) raise {
  guard @toml.parse(metadata) is TomlTable(fields) &&
    fields.length() == 2 &&
    fields.get("kind") is Some(TomlString("spore-scalar")) &&
    fields.get("expected_stdout") is Some(TomlString(expected)) else {
    fail("expected a spore-scalar case with expected_stdout")
  }
  for ty in [@model.Int, Bool] {
    if ty.normalize_output(expected) is Some(_) {
      return (ty, expected)
    }
  }
  fail("expected_stdout must be a canonical Spore scalar line")
}

///|
async fn regress(
  target : @spore_cli.Target,
  cases : String,
  base : String,
) -> Int32 {
  let names = @host.list_directory(cases).filter(name => !name.has_prefix("."))
  guard !names.is_empty() else { fail("no fixed Spore cases") }
  let mut failed = false
  for name in names {
    let path = "\{cases}/\{name}"
    let (ty, expected) = expectation(@host.read_text("\{path}/case.toml"))
    let source = @host.read_text("\{path}/main.sp")
    guard !source.trim().is_empty() else { fail("empty Spore case: \{name}") }
    let run = @app.run_spore(target, base, source, ty)
    let values = @engine.comparable_results(
      run.attempt.configurations,
      run.attempt.observations,
      prepare=@spore_cli.prepare,
      normalize=value => {
        ty.normalize(value, observer=target.revision is Some(_))
      },
    )
    let matched = run.attempt.comparison == Consistent &&
      values[0].1 == expected
    let record : Json = {
      "id": name,
      "expected_stdout": expected,
      "matched": matched,
      "comparison": run.attempt.comparison.to_json(),
      "attempt": run.attempt_directory,
    }
    println(record.stringify())
    if !matched {
      failed = true
    }
  }
  if failed {
    1
  } else {
    0
  }
}
