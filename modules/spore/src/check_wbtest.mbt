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
test "evidence groups vary one proof at a time under a fixed static expectation" {
  let expected = [true, true, false, true, true, false, true, true]
  for seed in [-2147483648, -1, 0, 1, 2, 3, 4, 5, 6, 7, 16, 31, 2147483647] {
    let group = evidence_group(seed)
    @debug.assert_eq(group.expect_accept, expected[seed & 7])
    @debug.assert_eq(group.to_json(), evidence_group(seed).to_json())
    let sources = group.members.map(item => item.source)
    @debug.assert_eq(sources.length(), 4)
    for source in sources {
      @debug.assert_eq(sources.filter(other => source == other).length(), 1)
    }
  }
}
