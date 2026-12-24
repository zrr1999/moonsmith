///|
test "static metadata cannot silently drop an expected type, lose context or weaken a rejection" {
  let rules = "rules = ['S-holes']\n"
  let binding = "[[binding]]\nname='a'\ntype='List[Int]'\n"
  let choices =
    #|requirement = 'implementation-defined'
    #|choice = 'C-diag-text'
    #|allowed = ['unspecified']
    #|consistency = 'per-implementation'
  let accept = static_case("x", "input", rules + binding, true)
  @debug.assert_eq(accept.expected_types, { "a": "List[Int]" })
  assert_false(static_case("y", "input", rules + choices, false).expect_accept)
  for
    (source, metadata, accepts) in [
      ("\n", rules, true),
      ("x", "rules=[]", true),
      ("x", "rules=[1]", true),
      ("x", rules + binding + binding, true),
      ("x", rules + binding, false),
      ("x", rules + "[context]\nuser_module=1", false),
      ("x", rules + "misspelled = true", true),
    ] {
    let input = Some(static_case("bad", source, metadata, accepts)) catch {
      _ => None
    }
    assert_true(input is None)
  }
}

///|
async test "a catalog is paired, nonempty and unambiguous across accept and reject" {
  let base = @fs.tmpdir(prefix="static-spore")
  defer @host.remove_tree(base)
  for kind in ["accept", "reject"] {
    @host.mkdir("\{base}/\{kind}")
  }
  async fn invalid() -> Bool {
    let result = Some(spore_static_cases(base)) catch { _ => None }
    result is None
  }
  assert_true(invalid())
  let rules = "rules = ['S-bind']\n"
  @host.write_new("\{base}/accept/x.toml", rules)
  assert_true(invalid())
  @host.write_new("\{base}/accept/x.sp", "static x = 1;")
  @debug.assert_eq(spore_static_cases(base).length(), 1)
  @host.write_new("\{base}/reject/x.sp", "static x: Bool = 1;")
  @host.write_new("\{base}/reject/x.toml", rules)
  assert_true(invalid())
}

///|
async test "a malformed static group cannot become a complete case" {
  let base = @fs.tmpdir(prefix="static-spore")
  defer @host.remove_tree(base)
  let target = @spore_cli.identify("/bin/echo").for_checks()
  let sample = @spore.evidence_group(7)
  let first = sample.members[0]
  for
    input in [
      { ..sample, members: [], },
      { ..sample, members: [first, first], },
      { ..sample, expected_types: { "x": "Int" }, },
      { ..sample, context: { "source": "wrong" }, },
    ] {
    let result = Some(run_spore_checks(target, base, input)) catch { _ => None }
    assert_true(result is None)
  }
  assert_true(@host.list_directory(base).is_empty())
}
