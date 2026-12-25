///|
async fn checking_cli(base : String) -> String {
  let path = "\{base}/check"
  let body =
    #|#!/bin/sh
    #|if test "$1" = --version; then echo fixture; exit; fi
    #|test "$*" = 'check --json main.sp' && test -s main.sp || exit 9
    #|if test -f "$0.reject" && test "${PWD##*/}" = 1; then
    #|  echo '{"status":"error","message":"missing","diagnostics":[{"code":"missing_evidence","severity":"error","message":"missing","primary_span":{"file":"main.sp"}}]}'
    #|  exit 1
    #|fi
    #|echo '{"status":"ok","errors":[]}'
  @fs.write_file(path, body, permission=0o700)
  path
}

///|
async fn single_attempt(directory : String) -> String {
  guard @host.list_directory("\{directory}/attempts") is [id] else {
    fail("expected a single attempt")
  }
  "\{directory}/attempts/\{id}"
}

///|
async test "static differences stay in Check and a replay takes fresh evidence" {
  let base = @fs.tmpdir(prefix="spore-static")
  defer @host.remove_tree(base)
  let binary = checking_cli(base)
  let out = "\{base}/out"
  @host.write_new("\{binary}.reject", "")
  @debug.assert_eq(cli([binary, "static", "sample", "7", "1", out]), 2)
  guard @host.list_directory(out) is [name] else { fail("missing sample") }
  let directory = "\{out}/\{name}"
  let attempt = single_attempt(directory)
  let original = @host.read_text("\{attempt}/attempt.json")
  let input = @artifacts.load_spore_checks(directory, with_observer=false)
  guard @json.parse(original)
    is Object({ "observations": raw, "result": Object(result), .. }) else {
    fail("expected a check attempt")
  }
  let observations : Array[@contracts.Observation] = @json.from_json(raw)
  let verdict : @contracts.Verdict = @json.from_json(result["verdict"])
  @debug.assert_eq(
    verdict,
    Finding({ phase: Check, configuration: "cli/inferred", kind: Mismatch, }),
  )
  @debug.assert_eq(result["complete"], true)
  assert_true(input.shape is Some(_))
  @debug.assert_eq(result.get("shape"), input.shape)
  @debug.assert_eq(observations.length(), 4)
  for i, o in observations {
    assert_true(o.phase == Check && o.injected_stdout is None)
    @debug.assert_eq(o.command.args, ["check", "--json", "main.sp"])
    @debug.assert_eq(
      @host.read_text("\{attempt}/\{i}/main.sp"),
      input.members[i].source,
    )
  }
  @fs.remove("\{binary}.reject")
  @debug.assert_eq(cli([binary, "static", "replay", directory]), 0)
  @debug.assert_eq(@host.read_text("\{attempt}/attempt.json"), original)
  @debug.assert_eq(cli([binary, "replay", directory]), 1)
  @fs.write_file("\{directory}/original-1.sp", "changed")
  @debug.assert_eq(cli([binary, "static", "replay", directory]), 1)
  @debug.assert_eq(@host.list_directory("\{directory}/attempts").length(), 2)
  @debug.assert_eq(cli([binary, "static", "sample", "2147483647", "2", out]), 1)
  @debug.assert_eq(
    cli([binary, "static", "sample", "24", "1", out, "spore-evidence-v2"]),
    2,
  )
  @debug.assert_eq(cli([binary, "static", "sample", "24", "1", out]), 0)
  @debug.assert_eq(
    cli([binary, "static", "sample", "24", "1", out, "unknown"]),
    1,
  )
  @debug.assert_eq(cli([binary, "static"]), 1)
}

///|
async test "v5 static replay needs neither a shape nor the original generator" {
  let base = @fs.tmpdir(prefix="spore-v5")
  defer @host.remove_tree(base)
  let binary = checking_cli(base)
  let group = @model.evidence_group(7)
  let directory = @artifacts.create_spore_checks(
    base,
    { ..group, id: "retired/0", shape: None, },
    with_observer=false,
  )
  @debug.assert_eq(cli([binary, "static", "replay", directory]), 0)
  let attempt = single_attempt(directory)
  for i, item in group.members {
    @debug.assert_eq(@host.read_text("\{attempt}/\{i}/main.sp"), item.source)
  }
}

///|
async test "catalog checks require type and context evidence without sending expected answers" {
  let base = @fs.tmpdir(prefix="spore-static")
  defer @host.remove_tree(base)
  let binary = checking_cli(base)
  let observer = "\{base}/observe"
  let revision = "0123456789012345678901234567890123456789"
  let cases = "\{base}/cases"
  let out = "\{base}/runs"
  @host.mkdir("\{cases}/accept")
  @host.mkdir("\{cases}/reject")
  let source = "static answer = 19;\n"
  @host.write_new("\{cases}/accept/a.sp", source)
  @host.write_new(
    "\{cases}/accept/a.toml",
    "rules=['S-bind']\n[[binding]]\nname='answer'\ntype='Int'\n",
  )
  @host.write_new("\{cases}/reject/b.sp", "static wrong: Int = true;\n")
  @host.write_new(
    "\{cases}/reject/b.toml",
    "rules=['S-bind']\n[context]\nuser_module='builtin'\n",
  )
  @debug.assert_eq(cli([binary, "static", "cases", cases, out]), 3)
  for name in @host.list_directory(out) {
    let directory = "\{out}/\{name}"
    let saved = @artifacts.load_spore_checks(directory, with_observer=false)
    let path = single_attempt(directory)
    let record = @json.parse(@host.read_text("\{path}/attempt.json"))
    guard record
      is Object(
        {
          "observations": Array(raw),
          "result": Object({ "complete": False, .. }),
          ..
        }
      ) else {
      fail("incomplete evidence expected")
    }
    @debug.assert_eq(raw.length(), if saved.expect_accept { 1 } else { 0 })
  }
  let response =
    #|case "$input" in
    #|  *user_module*) echo '{"parse":true,"ok":false,"code":"type_mismatch","start":0,"end":1,"error":"wrong"}' ;;
    #|  *) echo '{"parse":true,"ok":true,"types":{"answer":"Int"},"values":{},"errors":{},"warnings":[]}' ;;
    #|esac
  observer_fixture(base, "observe", response)
  let full = "\{base}/full"
  @debug.assert_eq(
    dispatch([
      binary, "static", "with-observer", observer, revision, "cases", cases, full,
    ]),
    0,
  )
  for name in @host.list_directory(full) {
    let directory = "\{full}/\{name}"
    let saved = @artifacts.load_spore_checks(directory, with_observer=true)
    let path = single_attempt(directory)
    let record = @json.parse(@host.read_text("\{path}/attempt.json"))
    assert_true(
      record is Object({ "declared_revision": String(sha), .. }) &&
      sha == revision,
    )
    guard @artifacts.load_runtimes(path) is Some([probe]) else {
      fail("missing binary identities")
    }
    @debug.assert_eq(probe.command.args, [
      "-a",
      "256",
      @host.canonical(binary),
      @host.canonical(observer),
    ])
    let received = @json.parse(@host.read_text("\{path}/0/observe.received"))
    if saved.expect_accept {
      @debug.assert_eq(received, { "stage": "static", "source": source })
      @debug.assert_eq(cli([binary, "static", "replay", directory]), 1)
      observer_fixture(base, "observe", response.replace(old="Int", new="Bool"))
      @debug.assert_eq(
        cli([
          binary, "static", "with-observer", observer, revision, "replay", directory,
        ]),
        2,
      )
    } else {
      @debug.assert_eq(received, {
        "stage": "static",
        "source": saved.members[0].source,
        "user_module": "builtin",
      })
    }
  }
  @debug.assert_eq(
    cli([
      binary, "static", "with-observer", binary, revision, "cases", cases, full,
    ]),
    1,
  )
}
