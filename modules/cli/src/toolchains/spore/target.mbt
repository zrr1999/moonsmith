///|
pub struct Target {
  version : @contracts.ProcessEvidence
  binary : @contracts.ProcessEvidence
  platform : @contracts.ProcessEvidence
}

///|
async fn probe(
  program : String,
  args : Array[String],
) -> @contracts.ProcessEvidence {
  let command : @contracts.Command = {
    program,
    args,
    cwd: @host.current_directory(),
    timeout_ms: 10000,
    output_limit: 65536,
  }
  let output = @host.execute(command)
  guard output.status == Exited(0) && !output.stdout.is_empty() else {
    fail("cannot identify \{program}: \{output.to_json().stringify()}")
  }
  { command, output, }
}

///|
pub async fn identify(path : String) -> Target {
  let compiler = @host.canonical(path)
  let binary = probe("/usr/bin/shasum", ["-a", "256", compiler])
  let version = probe(compiler, ["--version"])
  { version, binary, platform: @host.platform(), }
}

///|
pub fn configurations() -> Array[String] {
  ["spore-native", "spore-interp-rust"]
}

///|
pub fn prepare(configuration : String) -> @contracts.Phase? {
  match configuration {
    "spore-native" => Some(Build)
    "spore-interp-rust" => Some(Check)
    _ => None
  }
}

///|
pub async fn Target::observe(
  self : Target,
  directory : String,
  case : @contracts.SourceCase,
) -> Array[@contracts.Observation] {
  let compiler = self.version.command.program
  let output_dir = @host.new_directory("\{directory}/build-")
  defer @host.remove_tree(output_dir)
  let executable = "\{output_dir}/main"
  let observations = []
  for configuration in case.configurations {
    guard prepare(configuration) is Some(phase) else {
      fail("unknown Spore configuration: \{configuration}")
    }
    let native = phase == Build
    let command : @contracts.Command = {
      program: compiler,
      args: if native {
        ["build", "-o", executable, "main.sp"]
      } else {
        ["check", "main.sp"]
      },
      cwd: directory,
      timeout_ms: case.build_timeout_ms,
      output_limit: 65536,
    }
    let output = @host.execute(command)
    observations.push(@contracts.Observation::{
      configuration,
      phase,
      command,
      output,
      injected_stdout: None,
    })
    guard output.status == Exited(0) else { continue }
    let run = {
      ..command,
      program: if native {
        executable
      } else {
        compiler
      },
      args: if native {
        []
      } else {
        ["run", "--interpret", "main.sp"]
      },
      timeout_ms: case.run_timeout_ms,
    }
    observations.push({
      configuration,
      phase: Execute,
      command: run,
      output: @host.execute(run),
      injected_stdout: None,
    })
  }
  observations
}
