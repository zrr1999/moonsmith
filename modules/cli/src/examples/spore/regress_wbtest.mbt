///|
async test "agreement on a wrong reference value fails without losing later fixed cases" {
  let base = @fs.tmpdir(prefix="spore-fixed")
  defer @host.remove_tree(base)
  let binary = fixture(base)
  let cases = "\{base}/inputs"
  let out = "\{base}/runs"
  let args = [binary, "regress", cases, out]
  @host.mkdir(cases)
  @debug.assert_eq(cli(args[:]), 1)
  let metadata = "kind = \"spore-scalar\"\nexpected_stdout = \"42\\n\"\n"
  for name in ["a", "b"] {
    @host.mkdir("\{cases}/\{name}")
    @host.write_new("\{cases}/\{name}/main.sp", "fn main() -> Int { 42 }\n")
    @host.write_new("\{cases}/\{name}/case.toml", metadata)
  }
  @debug.assert_eq(cli(args[:]), 0)
  @fs.write_file("\{cases}/a/case.toml", metadata.replace(old="42", new="43"))
  @debug.assert_eq(cli(args[:]), 1)
  @debug.assert_eq(@host.list_directory(out).length(), 4)
  @fs.write_file("\{cases}/a/case.toml", metadata)
  @host.write_new("\{binary}.changed", "")
  @debug.assert_eq(dispatch(args[:]), 1)
  @fs.remove("\{binary}.changed")
  @fs.write_file("\{cases}/a/main.sp", "\n")
  @debug.assert_eq(cli(args[:]), 1)
  @fs.remove("\{cases}/a/main.sp")
  @debug.assert_eq(cli(args[:]), 1)
}

///|
async test "two matches cannot satisfy a three-observer reference" {
  let base = @fs.tmpdir(prefix="spore-partial")
  defer @host.remove_tree(base)
  let revision = "0123456789012345678901234567890123456789"
  let value =
    #|echo '{"ok":true,"parse":true,"types":{"main":"Bool"},"errors":{},"values":{"main":"false"}}'
  observer_fixture(base, "observe_native", value)
  observer_fixture(base, "observe", value)
  observer_fixture(base, "observe_spore", "exit 9")
  let cases = "\{base}/inputs"
  @host.mkdir("\{cases}/flag")
  @host.write_new("\{cases}/flag/main.sp", "static main = false;\n")
  @host.write_new(
    "\{cases}/flag/case.toml",
    "kind = \"spore-scalar\"\nexpected_stdout = \"false\\n\"\n",
  )
  let args = ["observers", base, revision, "regress", cases, "\{base}/runs"]
  @debug.assert_eq(dispatch(args[:]), 1)
  observer_fixture(base, "observe_spore", value)
  @debug.assert_eq(dispatch(args[:]), 0)
}

///|
test "fixed expectations require a typed canonical scalar, not just any shared output" {
  let metadata = "kind = \"spore-scalar\"\nexpected_stdout = \"true\\n\"\n"
  @debug.assert_eq(expectation(metadata), (@model.Bool, "true\n"))
  for
    bad in [
      metadata + "extra = 1",
      metadata.replace(old="true", new="-0"),
      metadata.replace(old="spore-scalar", new="other"),
    ] {
    let parsed = Some(expectation(bad)) catch { _ => None }
    assert_true(parsed is None)
  }
}
