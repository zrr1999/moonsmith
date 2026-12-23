///|
async fn fixture(base : String) -> String {
  let path = "\{base}/tool"
  let body =
    #|#!/bin/sh
    #|case "$1" in
    #|  --version) echo fixture ;;
    #|  build) cp "$0" "$3" && chmod +x "$3" ;;
    #|  check) exit 0 ;;
    #|  run) if test -f "$0.changed"; then echo 43; else echo 42; fi ;;
    #|  '') echo 42 ;;
    #|  *) exit 1 ;;
    #|esac
  @fs.write_file(path, body, permission=0o700)
  path
}

///|
async test "run and replay dispatch preserve the requested scalar protocol and case directory" {
  let base = @fs.tmpdir(prefix="spore-run")
  defer @host.remove_tree(base)
  let binary = fixture(base)
  let input = "\{base}/source.sp"
  let out = "\{base}/cases"
  @host.write_new(input, "fn main() -> Int { 42 }\n")
  @debug.assert_eq(dispatch([binary, "run", "int", input, out]), 0)
  guard @host.list_directory(out) is [name] else { fail("missing case") }
  let directory = "\{out}/\{name}"
  @debug.assert_eq(dispatch([binary, "replay", directory]), 0)
  @host.write_new("\{binary}.changed", "")
  @debug.assert_eq(cli([binary, "replay", directory]), 2)
  @debug.assert_eq(@host.list_directory("\{directory}/attempts").length(), 3)
  @debug.assert_eq(dispatch([binary, "run", "bool", input, out]), 3)
  for
    args in [
      [binary, "run", "float", input, out],
      [binary, "replay"],
      ["/usr/bin/false", "run", "int", input, out],
    ] {
    @debug.assert_eq(cli(args[:]), 1)
  }
  @debug.assert_eq(@host.list_directory(out).length(), 2)
}

///|
async test "compilation refusal saves an incomplete attempt, never a successful run" {
  let base = @fs.tmpdir(prefix="spore-refusal")
  defer @host.remove_tree(base)
  let binary = "\{base}/refuse"
  @fs.write_file(
    binary,
    "#!/bin/sh\necho fixture\ntest \"$1\" = --version\n",
    permission=0o700,
  )
  let run = @app.run_spore(@spore_cli.identify(binary), base, "bad", Int)
  @debug.assert_eq(report(run), 3)
  @debug.assert_eq(run.attempt.observations.map(o => o.phase), [Build, Check])
  let case = @artifacts.load_spore(run.directory)
  for
    invalid in [
      { ..case, language: "other", },
      { ..case, format_version: 2, },
      { ..case, result_protocol: "unknown", },
      { ..case, configurations: ["spore-native"], },
      { ..case, run_timeout_ms: 0, },
    ] {
    let directory = @artifacts.create_spore(base, invalid)
    @debug.assert_eq(cli([binary, "replay", directory]), 1)
    assert_true(@host.list_directory("\{directory}/attempts").is_empty())
  }
}
