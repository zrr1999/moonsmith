///|
pub struct SporeRun {
  directory : String
  attempt_directory : String
  attempt : @contracts.DifferentialAttempt
}

///|
async fn execute_spore(
  target : @spore_cli.Target,
  directory : String,
  case : @contracts.SourceCase,
  purpose : String,
  previous_binaries~ : Array[@contracts.ProcessEvidence]? = None,
) -> SporeRun {
  let observer = target.revision is Some(_)
  guard @spore.parse_protocol(case.result_protocol, observer~) is Some(ty) else {
    fail("unsupported result protocol: \{case.result_protocol}")
  }
  guard case.configurations == target.configurations() else {
    fail("unsupported Spore plan")
  }
  guard case.build_timeout_ms > 0 && case.run_timeout_ms > 0 else {
    fail("process budgets must be positive")
  }
  let attempt_directory = @artifacts.begin_attempt(directory)
  @host.write_new("\{attempt_directory}/main.sp", case.source)
  if observer {
    @host.write_new(
      "\{attempt_directory}/request.jsonl",
      @spore.request(case.source),
    )
  }
  let normalize = value => ty.normalize(value, observer~)
  let raw = target.observe(attempt_directory, case)
  if target.revision is Some(revision) {
    let replies : Map[String, Json] = Map([])
    for o in raw {
      replies[o.configuration] = if o.output.status == Exited(0) {
        ty.reply(o.output.stdout).to_json()
      } else {
        o.output.status.to_json()
      }
    }
    @artifacts.save_observer_replies(attempt_directory, revision, replies)
  }
  let observations = raw.map(o => {
    if case.injected &&
      o.configuration == case.configurations[1] &&
      o.phase == Execute &&
      o.output.status == Exited(0) {
      { ..o, injected_stdout: ty.inject(o.output.stdout, observer~), }
    } else {
      o
    }
  })
  let comparison = @engine.compare(
    case.configurations,
    observations,
    prepare=@spore_cli.prepare,
    normalize~,
  )
  let attempt : @contracts.DifferentialAttempt = {
    format_version: case.format_version,
    purpose,
    source: case.source,
    configurations: case.configurations,
    result_protocol: case.result_protocol,
    toolchain: target.identity,
    platform: target.platform,
    injected: case.injected,
    observations,
    comparison,
  }
  let runtimes = [target.binary]
  let report = @report.render_differential(
    attempt,
    runtimes~,
    original_runtimes=previous_binaries,
    observer_revision=target.revision,
  )
  @artifacts.finish_attempt(attempt_directory, attempt, report, runtimes~) catch {
    error => fail("attempt storage failed at \{attempt_directory}: \{error}")
  }
  { directory, attempt_directory, attempt, }
}

///|
pub async fn run_spore(
  target : @spore_cli.Target,
  base : String,
  source : String,
  ty : @spore.Ty,
  generation? : @contracts.GenerationRecord,
  injected~ : Bool = false,
) -> SporeRun {
  guard ty.protocol(observer=target.revision is Some(_))
    is Some(result_protocol) else {
    fail("Spore entry must be a scalar")
  }
  let case : @contracts.SourceCase = {
    format_version: 4,
    language: "spore",
    generation,
    source,
    result_protocol,
    configurations: target.configurations(),
    build_timeout_ms: 30000,
    run_timeout_ms: 2000,
    injected,
  }
  let directory = @artifacts.create_spore(base, case)
  execute_spore(target, directory, case, "original")
}

///|
async fn spore_input(
  target : @spore_cli.Target,
  directory : String,
) -> (String, @contracts.SourceCase, @contracts.DifferentialAttempt) {
  let (base, case, attempt) = @artifacts.load_spore_attempt(directory)
  if target.revision is Some(_) &&
    @host.read_text("\{directory}/request.jsonl") !=
    @spore.request(attempt.source) {
    fail("observer request does not match saved program")
  }
  (base, case, attempt)
}

///|
pub async fn replay_spore(
  target : @spore_cli.Target,
  directory : String,
) -> SporeRun {
  let directory = @host.canonical(directory)
  if !@host.exists("\{directory}/case.json") {
    let (base, case, attempt) = spore_input(target, directory)
    return execute_spore(
      target,
      base,
      { ..case, source: attempt.source, },
      "replay",
      previous_binaries=@artifacts.load_runtimes(directory),
    )
  }
  let case = @artifacts.load_spore(directory)
  let (_, previous_binaries) = @artifacts.original_environment(
    directory,
    version=case.format_version,
  )
  execute_spore(target, directory, case, "replay", previous_binaries~)
}
