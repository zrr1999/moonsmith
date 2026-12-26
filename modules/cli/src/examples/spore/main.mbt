///|
fn report(run : @app.SporeRun) -> Int32 {
  let record : Json = {
    "case": run.directory,
    "attempt": run.attempt_directory,
    "comparison": run.attempt.comparison.to_json(),
  }
  println(record.stringify())
  match run.attempt.comparison {
    Consistent => 0
    Difference(_, _) => 2
    Incomplete => 3
  }
}

///|
async fn dispatch(args : ArrayView[String]) -> Int32 {
  match args {
    [binary, "run", result, input, base] => {
      let ty = match result {
        "int" => @model.Int
        "bool" => @model.Bool
        _ => fail("expected int or bool")
      }
      report(
        @app.run_spore(
          @spore_cli.identify(binary),
          base,
          @host.read_text(input),
          ty,
        ),
      )
    }
    [binary, "sample", start, count, nodes, base] => {
      let start = @string.parse_int(start)
      let count = @string.parse_int(count)
      let max_nodes = @string.parse_int(nodes)
      guard count > 0 && count <= 10000 && start <= 2147483647 - (count - 1) else {
        fail("invalid Spore seed range")
      }
      let target = @spore_cli.identify(binary)
      let mut status = 0
      for i = 0; i < count; i = i + 1 {
        let (program, generation) = @model.synthesize(start + i, max_nodes~)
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
    [binary, "replay", directory] =>
      report(@app.replay_spore(@spore_cli.identify(binary), directory))
    _ =>
      fail(
        "expected SPORE followed by run int|bool FILE OUTPUT, sample SEED COUNT NODES OUTPUT or replay CASE",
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
