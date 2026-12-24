///|
pub struct CheckTarget {
  cli : Target
  observer : String?
  revision : String?
  binary : @contracts.ProcessEvidence
}

///|
pub async fn Target::for_checks(
  self : Target,
  observer? : (String, String),
) -> CheckTarget {
  guard self.revision is None else {
    fail("static checks require a Spore CLI target")
  }
  guard observer is Some((path, revision)) else {
    return { cli: self, observer: None, revision: None, binary: self.binary, }
  }
  validate_revision(revision)
  let program = @host.canonical(path)
  let compiler = self.identity.command.program
  guard program != compiler else { fail("expected a distinct static observer") }
  {
    cli: self,
    observer: Some(program),
    revision: Some(revision),
    binary: probe("/usr/bin/shasum", ["-a", "256", compiler, program]),
  }
}

///|
pub async fn CheckTarget::check(
  self : CheckTarget,
  directory : String,
  name : String,
  has_context~ : Bool,
) -> Array[@contracts.Observation] {
  let tools = []
  if !has_context {
    tools.push(("cli", self.cli.identity.command.program))
  }
  if self.observer is Some(path) {
    tools.push(("observe", path))
  }
  let observations : Array[@contracts.Observation] = []
  for (tool, program) in tools {
    let observer = tool == "observe"
    let command : @contracts.Command = {
      program,
      args: if observer {
        []
      } else {
        ["check", "--json", "main.sp"]
      },
      cwd: directory,
      timeout_ms: 30000,
      output_limit: 65536,
    }
    let output = if observer {
      @host.execute(command, stdin_path="\{directory}/request.jsonl")
    } else {
      @host.execute(command)
    }
    observations.push({
      configuration: "\{tool}/\{name}",
      phase: Check,
      command,
      output,
      injected_stdout: None,
    })
  }
  observations
}
