///|
async test "Spore reduction preserves raw outputs and separately confirms and replays the best source" {
  @host.mkdir("runs")
  let base = @host.new_directory("runs/spore-inject-")
  defer @host.remove_tree(base)
  let target = fixture_compiler(base, "fixture", "echo 42")
  let (program, generation) = @spore.synthesize(0, max_nodes=48)
  let run = run_spore(
    target,
    base,
    program.emit(),
    program.result,
    generation~,
    injected=true,
  )
  let path = "\{run.attempt_directory}/attempt.json"
  let before = @host.read_text(path)
  let progress = reduce_spore(target, run.attempt_directory, 8)
  @debug.assert_eq(progress.confirmation, Some(@contracts.Preserved))
  assert_true(progress.accepted > 0 && progress.candidates <= 8)
  assert_true(progress.best_cost.nodes < progress.original_cost.nodes)
  let confirmation = progress.confirmation_attempt.unwrap()
  assert_true(confirmation != progress.best_attempt)
  let (_, _, best) = @artifacts.load_spore_attempt(progress.best_attempt)
  let replay = replay_spore(target, confirmation)
  assert_true(replay.attempt_directory != confirmation)
  @debug.assert_eq(replay.attempt.source, best.source)
  @debug.assert_eq(
    replay.attempt.comparison,
    @contracts.Difference("spore-native", "spore-interp-rust"),
  )
  @debug.assert_eq(replay.attempt.observations[3].output.stdout, "42\n")
  @debug.assert_eq(replay.attempt.observations[3].injected_stdout, Some("0\n"))
  @debug.assert_eq(@host.read_text(path), before)
  @debug.assert_eq(
    @host.read_text("\{run.directory}/original.sp"),
    program.emit(),
  )
  let budget = reduce_spore(target, run.attempt_directory, 0)
  @debug.assert_eq(budget.candidates, 0)
  @debug.assert_eq(budget.best_cost, budget.original_cost)
  @debug.assert_eq(budget.confirmation, Some(@contracts.Preserved))
}

///|
async test "a missing initial difference and failing candidates cannot advance Spore reduction" {
  @host.mkdir("runs")
  let base = @host.new_directory("runs/spore-reject-")
  defer @host.remove_tree(base)
  let (program, generation) = @spore.synthesize(0, max_nodes=48)
  @host.write_new("\{base}/expected.sp", program.emit())
  let target = fixture_compiler(
    base,
    "different",
    "cmp -s main.sp '\{base}/expected.sp' || exit 5; echo 43",
  )
  let original = run_spore(
    target,
    base,
    program.emit(),
    program.result,
    generation~,
  )
  let failed = reduce_spore(target, original.attempt_directory, 2)
  @debug.assert_eq(failed.candidates, 2)
  @debug.assert_eq(failed.accepted, 0)
  @debug.assert_eq(failed.best_attempt, failed.original_attempt)
  @debug.assert_eq(failed.confirmation, Some(@contracts.Preserved))
  for trial in failed.trials {
    @debug.assert_eq(trial.status, @contracts.Undetermined)
    let (_, _, attempt) = @artifacts.load_spore_attempt(trial.attempt)
    @debug.assert_eq(attempt.comparison, @contracts.Incomplete)
  }
  let changed = fixture_compiler(base, "same", "echo 42")
  let lost = reduce_spore(changed, original.attempt_directory, 2)
  assert_true(lost.error is Some(_))
  @debug.assert_eq(lost.candidates, 0)
  assert_true(lost.confirmation is None)
}
