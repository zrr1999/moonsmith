///|
pub async fn reduce_spore(
  target : @spore_cli.Target,
  original : String,
  limit : Int32,
) -> @contracts.ReductionProgress {
  guard limit >= 0 && limit <= 64 else {
    fail("reduction limit must be between 0 and 64")
  }
  let input = @host.canonical(original)
  let (directory, case, saved) = spore_input(target, input)
  guard saved.purpose == "original" &&
    saved.source == case.source &&
    saved.comparison is Difference(first, second) else {
    fail("expected an original Spore difference")
  }
  guard case.generation is Some(record) else {
    fail("reduction requires a generated Spore program")
  }
  let (program, generation) = @spore.synthesize(
    record.seed,
    max_nodes=record.max_nodes,
    generator=@spore.parse_generator(record.generator),
  )
  let observer = target.revision is Some(_)
  guard generation == record &&
    program.emit() == saved.source &&
    program.result.protocol(observer~) == Some(saved.result_protocol) else {
    fail("Spore generator does not reproduce the saved program")
  }
  let normalize = value => program.result.normalize(value, observer~)
  guard @engine.compare(
      case.configurations,
      saved.observations,
      prepare=@spore_cli.prepare,
      normalize~,
    ) ==
    saved.comparison else {
    fail("saved Spore observations do not establish the selected difference")
  }
  let predicate = @engine.difference_predicate(first, second)
  let assess = (run : SporeRun) => {
    @engine.differential_assessment(
      case.configurations,
      run.attempt.observations,
      prepare=@spore_cli.prepare,
      normalize~,
    )
  }
  // Re-establish the saved pair on the selected target before offering any candidates.
  let initial = execute_spore(target, directory, case, "reduction-start")
  let progress = search_reduction(
    initial.attempt_directory,
    program.cost(),
    limit,
    predicate,
    search=() => {
      @engine.Reducer::new(
        program,
        assess(initial),
        predicate,
        id=initial.attempt_directory,
        limit~,
        valid=p => p.result == program.result,
        better=(a, b) => a.smaller(b),
        operations=[p => p.candidates()],
      )
    },
    cost_model="spore-nodes-magnitude-bits-bytes-v1",
    cost=p => p.cost(),
    evaluate=(p, purpose) => {
      let run = execute_spore(
        target,
        directory,
        { ..case, source: p.emit(), },
        purpose,
      )
      (run.attempt_directory, assess(run))
    },
  )
  @artifacts.save_spore_reduction(input, first, second, progress)
  progress
}
