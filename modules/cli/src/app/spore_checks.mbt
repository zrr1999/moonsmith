///|
pub struct SporeCheckRun {
  summary : Json
  verdict : @contracts.Verdict
}

///|
fn assess_checks(
  input : @contracts.CheckCase,
  replies : Map[String, @spore.CheckReply],
) -> @contracts.Assessment raise {
  let signatures = []
  let bindings = input.expected_types.keys().to_array()
  bindings.sort()
  for binding in bindings {
    let configuration = "observe/\{input.members[0].name}"
    let actual = match replies.get(configuration) {
      Some(Accepted(types)) => types.get(binding)
      _ => None
    }
    signatures.push(
      ("\{configuration}:\{binding}", input.expected_types[binding], actual),
    )
  }
  @engine.check_assessment(
    input.expect_accept,
    replies.to_array().map(pair => (pair.0, pair.1.decision())),
    signatures~,
  )
}

///|
pub async fn run_spore_checks(
  target : @spore_cli.CheckTarget,
  base : String,
  input : @contracts.CheckCase,
) -> SporeCheckRun {
  execute_checks(target, base, input, replay=false)
}

///|
pub async fn replay_spore_checks(
  target : @spore_cli.CheckTarget,
  directory : String,
) -> SporeCheckRun {
  let base = @host.canonical(directory)
  let input = @artifacts.load_spore_checks(
    base,
    with_observer=target.observer is Some(_),
  )
  execute_checks(target, base, input, replay=true)
}

///|
async fn execute_checks(
  target : @spore_cli.CheckTarget,
  base : String,
  input : @contracts.CheckCase,
  replay~ : Bool,
) -> SporeCheckRun {
  guard !input.id.trim().is_empty() &&
    !input.rules.is_empty() &&
    !input.members.is_empty() &&
    input.members.length() <= 4 &&
    (
      input.expected_types.is_empty() ||
      (input.expect_accept && input.members.length() == 1)
    ) else {
    fail("invalid static Spore group")
  }
  let names : Array[String] = []
  let requests = []
  for item in input.members {
    guard !item.name.is_empty() &&
      !names.contains(item.name) &&
      !item.source.trim().is_empty() else {
      fail("invalid static Spore source: \{item.name}")
    }
    names.push(item.name)
    requests.push(@spore.check_request(item.source, input.context))
  }
  let with_observer = target.observer is Some(_)
  let directory = if replay {
    base
  } else {
    @artifacts.create_spore_checks(base, input, with_observer~)
  }
  let attempt = @artifacts.begin_attempt(directory)
  let observations = []
  let replies : Map[String, @spore.CheckReply] = Map([])
  for i, item in input.members {
    let path = "\{attempt}/\{i}"
    @host.mkdir(path)
    @host.write_new("\{path}/main.sp", item.source)
    if with_observer {
      @host.write_new("\{path}/request.jsonl", requests[i])
    }
    let raw = target.check(
      path,
      item.name,
      has_context=!input.context.is_empty(),
    )
    if raw.is_empty() {
      replies["cli/\{item.name}"] = UnsupportedContext
    }
    for o in raw {
      observations.push(o)
      replies[o.configuration] = @spore.check_reply(
        o.output,
        observer=target.observer == Some(o.command.program),
        standard=input.context.contains("standard_module"),
      )
    }
  }
  let assessment = assess_checks(input, replies)
  let verdict = @engine.summarize(assessment)
  let summary : Json = {
    "id": input.id,
    "shape": input.shape.unwrap_or(Json::null()),
    "case": directory,
    "attempt": attempt,
    "expect_accept": input.expect_accept,
    "expected_types": Json(input.expected_types),
    "outcomes": Json(replies),
    "checks": Json(assessment.results()),
    "complete": assessment.is_complete(),
    "verdict": verdict.to_json(),
  }
  let record : Json = {
    "format_version": 5,
    "purpose": if replay {
      "replay"
    } else {
      "original"
    },
    "toolchain": target.cli.identity.to_json(),
    "platform": target.cli.platform.to_json(),
    "declared_revision": match target.revision {
      Some(revision) => Json(revision)
      None => Json::null()
    },
    "observations": Json(observations),
    "result": summary,
  }
  @artifacts.finish_attempt(
    attempt,
    record,
    @report.render_checks(input, assessment, verdict),
    runtimes=[target.binary],
  )
  { summary, verdict, }
}
