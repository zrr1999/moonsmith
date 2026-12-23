///|
async fn fixture_compiler(
  base : String,
  name : String,
  interpreted : String,
) -> @spore_cli.Target {
  let path = "\{base}/\{name}"
  let body =
    $|#!/bin/sh
    $|set -eu
    $|case "$1" in
    $|  --version) echo fixture ;;
    $|  build)
    $|    test "$2" = -o && test "$4" = main.sp
    $|    { echo '#!/bin/sh'; echo 'echo 42'; } > "$3"
    $|    chmod +x "$3" ;;
    $|  check) test "$2" = main.sp ;;
    $|  run) test "$2" = --interpret && test "$3" = main.sp; \{interpreted} ;;
    $|  *) exit 99 ;;
    $|esac
  @fs.write_file(path, body, permission=0o700)
  @spore_cli.identify(path)
}

///|
async test "Spore replay uses saved source, not the generator or original command" {
  @host.mkdir("runs")
  let base = @host.new_directory("runs/spore-")
  defer @host.remove_tree(base)
  let source = "fn main() -> Int { 42 }\n"
  let first = fixture_compiler(base, "first", "echo 42")
  let original = run_spore(
    first,
    base,
    source,
    Int,
    generation=saved_fixture(source).generation,
  )
  @debug.assert_eq(original.attempt.comparison, @contracts.Consistent)
  let path = "\{original.attempt_directory}/attempt.json"
  let before = @host.read_text(path)
  let other = fixture_compiler(base, "other", "echo 43")
  let replay = replay_spore(other, original.directory)
  @debug.assert_eq(
    replay.attempt.comparison,
    @contracts.Difference("spore-native", "spore-interp-rust"),
  )
  @debug.assert_eq(replay.attempt.observations.map(o => o.phase), [
    Build,
    Execute,
    Check,
    Execute,
  ])
  @debug.assert_eq(@host.read_text(path), before)
  @debug.assert_eq(
    @host.read_text("\{replay.attempt_directory}/main.sp"),
    source,
  )
  @debug.assert_eq(
    @artifacts.load_runtimes(replay.attempt_directory),
    Some([other.binary]),
  )
  let interrupted = @artifacts.begin_attempt(original.directory)
  @host.write_new("\{interrupted}/report.md", "occupied")
  let failed = try {
    @artifacts.finish_attempt(interrupted, replay.attempt, "replacement")
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_false(@host.exists("\{interrupted}/attempt.json"))
  @debug.assert_eq(@host.read_text("\{interrupted}/report.md"), "occupied")
  @fs.write_file("\{original.directory}/original.sp", "changed")
  let rejected = try {
    ignore(replay_spore(first, original.directory))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  @debug.assert_eq(
    @host.list_directory("\{original.directory}/attempts").length(),
    3,
  )
}

///|
async test "invalid output, nonzero exits and timeouts never become scalar differences" {
  @host.mkdir("runs")
  let base = @host.new_directory("runs/spore-status-")
  defer @host.remove_tree(base)
  for
    (name, action, status) in [
      ("malformed", "echo 01", @contracts.Exited(0)),
      ("exit", "echo 43; exit 5", Exited(5)),
      ("blocked", "exec sleep 20", TimedOut),
    ] {
    let target = fixture_compiler(base, name, action)
    let run = run_spore(target, base, "fn main() -> Int { 42 }", Int)
    @debug.assert_eq(run.attempt.comparison, @contracts.Incomplete)
    @debug.assert_eq(run.attempt.observations[3].output.status, status)
  }
}
