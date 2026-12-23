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
    [binary, "replay", directory] =>
      report(@app.replay_spore(@spore_cli.identify(binary), directory))
    _ => fail("expected SPORE run int|bool FILE OUTPUT or SPORE replay CASE")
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
