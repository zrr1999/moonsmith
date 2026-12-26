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
  guard @spore.parse_protocol(case.result_protocol) is Some(ty) else {
    fail("unsupported result protocol: \{case.result_protocol}")
  }
  guard case.configurations == @spore_cli.configurations() else {
    fail("unsupported Spore plan")
  }
  guard case.build_timeout_ms > 0 && case.run_timeout_ms > 0 else {
    fail("process budgets must be positive")
  }
  let attempt_directory = @artifacts.begin_attempt(directory)
  @host.write_new("\{attempt_directory}/main.sp", case.source)
  let normalize = value => ty.normalize_output(value)
  let observations = target
    .observe(attempt_directory, case)
    .map(o => {
      if case.injected &&
        o.configuration == "spore-interp-rust" &&
        o.phase == Execute &&
        o.output.status == Exited(0) &&
        normalize(o.output.stdout) is Some(value) {
        let changed = match value {
          "true\n" => "false\n"
          "false\n" => "true\n"
          "0\n" => "1\n"
          _ => "0\n"
        }
        { ..o, injected_stdout: Some(changed), }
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
    toolchain: target.version,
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
  guard ty.protocol() is Some(result_protocol) else {
    fail("Spore entry must be a scalar")
  }
  let case : @contracts.SourceCase = {
    format_version: 4,
    language: "spore",
    generation,
    source,
    result_protocol,
    configurations: @spore_cli.configurations(),
    build_timeout_ms: 30000,
    run_timeout_ms: 2000,
    injected,
  }
  let directory = @artifacts.create_spore(base, case)
  execute_spore(target, directory, case, "original")
}

///|
pub async fn replay_spore(
  target : @spore_cli.Target,
  directory : String,
) -> SporeRun {
  let directory = @host.canonical(directory)
  if !@host.exists("\{directory}/case.json") {
    let (base, case, attempt) = @artifacts.load_spore_attempt(directory)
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
