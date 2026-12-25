///|
test "the static CLI needs both a terminal reply and a compatible process status" {
  let ok = "{\"status\":\"ok\",\"errors\":[]}\n"
  let warning =
    #|{"severity":"warning","message":"w","diagnostic":{"severity":"warning"}}
  fn reply(status : @contracts.ProcessStatus, stdout : String) -> CheckReply {
    check_reply({ status, stdout, stderr: "", }, observer=false)
  }
  @debug.assert_eq(
    reply(Exited(0), warning + "\n" + warning + "\n" + ok),
    Accepted({}),
  )
  for
    text in [
      ok + ok,
      warning + "\n",
      "junk\n" + ok,
      "{}",
      "[]\n",
      "{\"status\":\"ok\",\"status\":\"ok\",\"errors\":[]}\n",
    ] {
    @debug.assert_eq(reply(Exited(0), text), Invalid)
  }
  for status in [@contracts.TimedOut, OutputLimit, HostError("io"), Exited(101)] {
    @debug.assert_eq(reply(status, ok), Failed(status))
    assert_true(reply(status, ok).decision() is None)
  }
  @debug.assert_eq(reply(Exited(1), ok), Invalid)
  fn diagnostic(code : String, file : String) -> Json {
    {
      "code": code,
      "message": "bad input",
      "severity": "error",
      "primary_span": { "file": file },
    }
  }
  fn error(items : Array[Json]) -> String {
    let line : Json = {
      "status": "error",
      "message": "failure",
      "diagnostics": Json(items),
    }
    line.stringify() + "\n"
  }
  let bad = diagnostic("missing_evidence", "main.sp")
  @debug.assert_eq(reply(Exited(1), error([bad])), Rejected("missing_evidence"))
  @debug.assert_eq(reply(Exited(0), error([bad])), Invalid)
  @debug.assert_eq(
    reply(Exited(1), error([bad, diagnostic("parse-error", "main.sp")])),
    ParseError,
  )
  for
    text in [
      error([]),
      error([bad, diagnostic("io", "elsewhere.sp")]),
      "{\"status\":\"error\",\"message\":\"unavailable\"}\n",
    ] {
    assert_true(reply(Exited(1), text).decision() is None)
  }
}

///|
test "the static observer accepts only a static envelope and exposes its actual signatures" {
  fn reply(line : String, standard : Bool) -> CheckReply {
    check_reply(
      { status: Exited(0), stdout: line + "\n", stderr: "", },
      observer=true,
      standard~,
    )
  }
  let ok =
    #|{"parse":true,"ok":true,"types":{"x":"Int"},"values":{},"errors":{},"warnings":[]}
  let wrong_type =
    #|{"parse":true,"ok":true,"types":{"x":42},"values":{},"errors":{},"warnings":[]}
  let value =
    #|{"parse":true,"ok":true,"types":{"x":"Int"},"values":{"x":"9"},"errors":{},"warnings":[]}
  let rejected =
    #|{"parse":true,"ok":false,"error":"type mismatch","code":"type_mismatch","start":1,"end":2}
  let standard = "{\"parse\":true,\"ok\":true}"
  @debug.assert_eq(reply(ok, false), Accepted({ "x": "Int" }))
  @debug.assert_eq(reply(rejected, false), Rejected("type_mismatch"))
  @debug.assert_eq(reply(standard, true), Accepted({}))
  @debug.assert_eq(
    reply("{\"parse\":false,\"error\":\"parse\"}", false),
    ParseError,
  )
  for
    text in [
      standard,
      value,
      wrong_type,
      ok + "\n" + ok,
      "false",
      "{\"ok\":false}",
    ] {
    @debug.assert_eq(reply(text, false), Invalid)
  }
  for
    context in [
      { "standard_module": "unknown" },
      { "user_module": "" },
      { "other": "x" },
      { "standard_module": "os", "user_module": "os" },
    ] {
    let result = Some(check_request("input", context)) catch { _ => None }
    assert_true(result is None)
  }
}

///|
test "proof search respects polarity, subject identity, aliases and independent parameters" {
  let scope : Array[Evidence] = []
  let goal = Goal::Holds(Nonzero, 0)
  let given = Frame::Parameter(0, erased=false)
  let request = Proof::Infer
  scope.push(given.introduce(scope))
  scope.push(Frame::Failure(Pair).introduce(scope))
  scope.push(Frame::Alias(0).introduce(scope))
  assert_true(request.checks(scope, Refutes(Pair, 1), erased=false))
  assert_false(request.checks(scope, Holds(Pair, 1), erased=false))
  assert_false(request.checks(scope, Holds(Nonzero, 1), erased=true))
  let copied = Proof::Copy(2, Copy(3, Infer))
  assert_true(copied.checks(scope, goal, erased=false))
  scope.push(given.introduce(scope))
  assert_true(Proof::Local(2).checks(scope, goal, erased=false))
  assert_true(Proof::Copy(2, Infer).checks(scope, goal, erased=false))
  assert_true(request.checks(scope, goal, erased=true))
  @debug.assert_eq(
    EvidenceVersion::EvidenceV3.select(scope, goal, erased=true),
    Some(0),
  )
  assert_false(request.checks(scope, goal, erased=true, version=EvidenceV2))
}

///|
test "the version fixes the policy, not the seed or compiler response" {
  for seed in [24, 30] {
    let old = evidence_group(seed, version=EvidenceV2)
    let current = evidence_group(seed)
    @debug.assert_eq(old.shape, current.shape)
    @debug.assert_eq(old.id, "spore-evidence-v2/\{seed}")
    assert_false(old.expect_accept)
    assert_true(current.expect_accept)
  }
  let scope = [Frame::Parameter(0, erased=true).introduce([])]
  scope.push(Frame::Parameter(0, erased=false).introduce(scope))
  let version = EvidenceVersion::EvidenceV3
  @debug.assert_eq(
    version.select(scope, Holds(Nonzero, 0), erased=true),
    Some(0),
  )
  @debug.assert_eq(
    version.select(scope, Holds(Nonzero, 0), erased=false),
    Some(1),
  )
}

///|
test "an erased argument may use a witness that a runtime let cannot read" {
  let scope = [Frame::Parameter(0, erased=true).introduce([])]
  for proof in [Proof::Local(0), Infer, Block(Local(0)), Copy(0, Infer)] {
    assert_true(proof.checks(scope, Holds(Nonzero, 0), erased=true))
    assert_false(proof.checks(scope, Holds(Nonzero, 0), erased=false))
  }
}

///|
test "evidence groups explore bounded combinations, not just new constants" {
  let paths : Map[String, Unit] = Map([])
  let empty_uses : Map[String, Unit] = Map([])
  for seed = -128; seed < 128; seed = seed + 1 {
    let group = evidence_group(seed)
    guard group.shape is Some(Object(shape)) &&
      shape.get("path") is Some(Array(path)) else {
      fail("missing scope path")
    }
    assert_true(path.length() >= 1 && path.length() <= 6)
    let steps = path.map(frame => {
      match frame {
        Array([tag, ..]) => tag
        _ => frame
      }
    })
    paths[Json::array(steps).stringify()] = ()
    if shape.get("target") is Some(String("Empty")) {
      guard shape.get("consumer") is Some(String(kind)) else {
        fail("missing Empty consumer")
      }
      assert_true(group.expect_accept)
      empty_uses[kind] = ()
    }
    let sources = group.members.map(item => item.source)
    @debug.assert_eq(sources.length(), 4)
    for source in sources {
      @debug.assert_eq(sources.filter(other => source == other).length(), 1)
    }
  }
  assert_true(paths.length() > 128)
  @debug.assert_eq(empty_uses, {
    "Eliminate": (),
    "Quotient": (),
    "Remainder": (),
  })
  for seed in [-2147483648, -1, 0, 2147483647] {
    let group = evidence_group(seed)
    @debug.assert_eq(group.id, "spore-evidence-v3/\{seed}")
    @debug.assert_eq(group.to_json(), evidence_group(seed).to_json())
  }
}
