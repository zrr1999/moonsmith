///|
fn report(run : @app.SporeRun) -> Int32 {
  let record : Json = {
    "case": run.directory,
    "attempt": run.attempt_directory,
    "comparison": run.attempt.comparison.to_json(),
    "injected": run.attempt.injected,
  }
  println(record.stringify())
  match run.attempt.comparison {
    Consistent => 0
    Difference(_, _) => 2
    Incomplete => 3
  }
}

///|
fn generator_option(args : ArrayView[String]) -> @model.Generator raise {
  match args {
    [] => ScalarV1
    [name] => @model.parse_generator(name)
    _ => fail("expected at most one Spore generator")
  }
}

///|
fn seed_range(first : String, size : String) -> (Int32, Int32) raise {
  let start = @string.parse_int(first)
  let count = @string.parse_int(size)
  guard count > 0 && count <= 10000 && start <= 2147483647 - (count - 1) else {
    fail("invalid Spore seed range")
  }
  (start, count)
}

///|
async fn dispatch(args : ArrayView[String]) -> Int32 {
  let (target, operation) = match args {
    ["observers", directory, revision, .. rest] =>
      (@spore_cli.observers(directory, revision), rest)
    ["observers", ..] => fail("expected observers DIRECTORY COMMIT")
    [binary, .. rest] => (@spore_cli.identify(binary), rest)
    _ => fail("missing Spore target")
  }
  match operation {
    ["static", .. rest] => static_checks(target, rest)
    ["run", result, input, base] => {
      let ty = match result {
        "int" => @model.Int
        "bool" => @model.Bool
        _ => fail("expected int or bool")
      }
      report(@app.run_spore(target, base, @host.read_text(input), ty))
    }
    ["sample", start, count, nodes, base, .. options] => {
      let generator = generator_option(options)
      let (start, count) = seed_range(start, count)
      let max_nodes = @string.parse_int(nodes)
      let mut status = 0
      for i = 0; i < count; i = i + 1 {
        let (program, generation) = @model.synthesize(
          start + i,
          max_nodes~,
          generator~,
        )
        let code = report(
          @app.run_spore(
            target,
            base,
            program.emit(),
            program.result,
            generation~,
          ),
        )
        if code == 2 || status == 0 {
          status = code
        }
      }
      status
    }
    ["inject", seed, nodes, base, .. options] => {
      let (program, generation) = @model.synthesize(
        @string.parse_int(seed),
        max_nodes=@string.parse_int(nodes),
        generator=generator_option(options),
      )
      report(
        @app.run_spore(
          target,
          base,
          program.emit(),
          program.result,
          generation~,
          injected=true,
        ),
      )
    }
    ["reduce", original, limit] => {
      let progress = @app.reduce_spore(
        target,
        original,
        @string.parse_int(limit),
      )
      println(progress.to_json().stringify())
      if progress.error is None && progress.confirmation is Some(Preserved) {
        0
      } else {
        3
      }
    }
    ["regress", cases, base] => regress(target, cases, base)
    ["replay", directory] => report(@app.replay_spore(target, directory))
    _ =>
      fail(
        "expected SPORE or observers DIRECTORY COMMIT followed by run int|bool FILE OUTPUT, sample SEED COUNT NODES OUTPUT [GENERATOR], regress CASES OUTPUT, inject SEED NODES OUTPUT [GENERATOR], reduce ATTEMPT LIMIT, replay CASE|ATTEMPT or static ...",
      )
  }
}

///|
async fn cli(args : ArrayView[String]) -> Int32 {
  dispatch(args) catch {
    error => {
      let message : Json = { "error": error.to_string() }
      println(message.stringify())
      1
    }
  }
}

///|
async fn main {
  @host.exit(cli(@host.arguments()[1:]))
}
