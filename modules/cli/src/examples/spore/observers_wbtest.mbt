///|
async fn observer_fixture(
  base : String,
  name : String,
  response : String,
) -> Unit {
  let script =
    #|#!/bin/sh
    #|IFS= read -r input || exit 7
    #|if IFS= read -r extra; then exit 8; fi
    #|printf '%s\n' "$input" > "${0##*/}.received"
  @fs.write_file("\{base}/\{name}", script + "\n" + response, permission=0o700)
}

///|
async test "each observer receives the same request; no fallback or vote fills missing evidence" {
  let base = @fs.tmpdir(prefix="spore-observers")
  defer @host.remove_tree(base)
  let revision = "0123456789012345678901234567890123456789"
  let value =
    #|echo '{"ok":true,"parse":true,"types":{"main":"Int"},"errors":{},"values":{"main":"42"}}'
  let unsupported =
    #|echo '{"ok":true,"parse":true,"types":{"main":"Int"},"errors":{},"values":{},"unsupported":["main"]}'
  observer_fixture(base, "observe_native", value)
  observer_fixture(base, "observe", value)
  observer_fixture(base, "observe_spore", unsupported)
  let target = @spore_cli.observers(base, revision)
  let source = "static main = 42;\n"
  let first = @app.run_spore(target, base, source, Int)
  @debug.assert_eq(report(first), 3)
  let directory = first.attempt_directory
  let request = @host.read_text("\{directory}/request.jsonl")
  @debug.assert_eq(request, @model.request(source))
  for name in ["observe_native", "observe", "observe_spore"] {
    @debug.assert_eq(@host.read_text("\{directory}/\{name}.received"), request)
  }
  let evidence = @json.parse(@host.read_text("\{directory}/observer.json"))
  assert_true(
    evidence
    is Object(
      {
        "binding": String("main"),
        "declared_revision": String(id),
        "raw_outcomes": Object({ "observe_spore": String("Unsupported"), .. }),
        ..
      }
    ) &&
    id == revision,
  )
  observer_fixture(base, "observe_spore", "exit 9")
  let failed = @app.replay_spore(
    @spore_cli.observers(base, revision),
    directory,
  )
  @debug.assert_eq(report(failed), 3)
  @debug.assert_eq(failed.attempt.observations[2].output.status, Exited(9))
  observer_fixture(base, "observe_spore", value)
  @debug.assert_eq(
    cli(["observers", base, revision, "replay", first.directory]),
    0,
  )
  @fs.write_file("\{directory}/request.jsonl", "{}\n")
  @debug.assert_eq(cli(["observers", base, revision, "replay", directory]), 1)
  @debug.assert_eq(
    @host.list_directory("\{first.directory}/attempts").length(),
    3,
  )
}

///|
async test "a fixed observer pair survives reduction even when the third cannot evaluate main" {
  let base = @fs.tmpdir(prefix="spore-observer-pair")
  defer @host.remove_tree(base)
  let revision = "abcdef0123456789abcdef0123456789abcdef01"
  let value =
    #|echo '{"ok":true,"parse":true,"types":{"main":"() -> Int"},"errors":{},"values":{"main":"0"}}'
  let limited =
    #|echo '{"ok":true,"parse":true,"types":{"main":"() -> Int"},"errors":{"main":"bootstrap step limit exhausted"},"values":{}}'
  observer_fixture(base, "observe_native", value)
  observer_fixture(base, "observe", value)
  observer_fixture(base, "observe_spore", limited)
  let target = @spore_cli.observers(base, revision)
  let (program, generation) = @model.synthesize(0, max_nodes=48)
  let run = @app.run_spore(
    target,
    base,
    program.emit(),
    program.result,
    generation~,
    injected=true,
  )
  @debug.assert_eq(report(run), 2)
  let reduced = @app.reduce_spore(target, run.attempt_directory, 4)
  assert_true(reduced.accepted > 0 && reduced.confirmation is Some(Preserved))
  let replay = @app.replay_spore(target, reduced.confirmation_attempt.unwrap())
  assert_true(
    replay.attempt.comparison is Difference("observe_native", "observe"),
  )
  guard replay.attempt.observations is [a, b, c] else {
    fail("expected direct observations")
  }
  assert_true(a.phase == Execute && b.phase == Execute && c.phase == Execute)
  @debug.assert_eq(a.output.stdout, b.output.stdout)
  @debug.assert_eq(@model.Int.reply(b.injected_stdout.unwrap()), Value("1\n"))
  @debug.assert_eq(@model.Int.reply(c.output.stdout), StepLimit)
}

///|
async test "a malformed target or duplicate observer path cannot create a case" {
  let base = @fs.tmpdir(prefix="spore-target")
  defer @host.remove_tree(base)
  let out = "\{base}/cases"
  observer_fixture(base, "observe_native", "exit 0")
  @fs.symlink(target="observe_native", "\{base}/observe")
  for revision in ["main", "0123456789012345678901234567890123456789"] {
    @debug.assert_eq(
      cli(["observers", base, revision, "sample", "0", "1", "48", out]),
      1,
    )
  }
  @debug.assert_eq(cli(["observers", base]), 1)
  @debug.assert_eq(cli([]), 1)
  assert_false(@host.exists(out))
}
