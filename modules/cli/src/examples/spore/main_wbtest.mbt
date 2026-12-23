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
async test "batches keep every seed and incomplete observations cannot mask a difference" {
  let base = @fs.tmpdir(prefix="spore-batch")
  defer @host.remove_tree(base)
  let binary = fixture(base)
  let out = "\{base}/cases"
  for (start, count) in [("0", "0"), ("0", "10001"), ("2147483647", "2")] {
    @debug.assert_eq(cli([binary, "sample", start, count, "48", out]), 1)
  }
  assert_false(@host.exists(out))
  // The fixture emits integers only. Seeds 1 and 2 require Boolean observations.
  @debug.assert_eq(cli([binary, "sample", "0", "4", "48", out]), 3)
  let seeds = []
  for name in @host.list_directory(out) {
    let case = @artifacts.load_spore("\{out}/\{name}")
    seeds.push(case.generation.unwrap().seed)
  }
  seeds.sort()
  @debug.assert_eq(seeds, [0, 1, 2, 3])
  @host.write_new("\{binary}.changed", "")
  @debug.assert_eq(cli([binary, "sample", "1", "3", "48", out]), 2)
  @debug.assert_eq(@host.list_directory(out).length(), 7)
}

///|
async test "a guarded sample records its generator and reduction restores it" {
  let base = @fs.tmpdir(prefix="spore-guards")
  defer @host.remove_tree(base)
  let binary = fixture(base)
  let out = "\{base}/cases"
  let generator = "spore-guards-v1"
  for
    args in [
      [binary, "sample", "0", "1", "3", out, generator],
      [binary, "sample", "0", "1", "4", out, "unknown"],
      [binary, "inject", "0", "4", out, generator, "extra"],
    ] {
    @debug.assert_eq(cli(args[:]), 1)
  }
  assert_false(@host.exists(out))
  @debug.assert_eq(cli([binary, "sample", "0", "1", "4", out, generator]), 0)
  guard @host.list_directory(out) is [name] else { fail("missing sample") }
  let saved = @artifacts.load_spore("\{out}/\{name}")
  @debug.assert_eq(saved.generation.unwrap().generator, generator)
  let fault = "\{base}/fault"
  @debug.assert_eq(cli([binary, "inject", "0", "4", fault, generator]), 2)
  guard @host.list_directory(fault) is [id] else { fail("missing injection") }
  let directory = "\{fault}/\{id}"
  let case = @artifacts.load_spore(directory)
  @debug.assert_eq(case.source, saved.source)
  guard @host.list_directory("\{directory}/attempts") is [run] else {
    fail("missing original attempt")
  }
  let original = "\{directory}/attempts/\{run}"
  @debug.assert_eq(cli([binary, "reduce", original, "4"]), 0)
  let wrong = { ..case.generation.unwrap(), generator: "spore-scalar-v1", }
  let stale = { ..case, generation: Some(wrong), }
  @fs.write_file("\{directory}/case.json", stale.to_json().stringify())
  @debug.assert_eq(cli([binary, "reduce", original, "4"]), 1)
  @debug.assert_eq(cli([binary, "replay", original]), 2)
}

///|
async test "the injection command distinguishes confirmed reduction from invalid material" {
  let base = @fs.tmpdir(prefix="spore-reduce")
  defer @host.remove_tree(base)
  let binary = fixture(base)
  let out = "\{base}/cases"
  @debug.assert_eq(cli([binary, "inject", "0", "48", out]), 2)
  guard @host.list_directory(out) is [name] else {
    fail("missing injected case")
  }
  let directory = "\{out}/\{name}"
  let attempts = "\{directory}/attempts"
  guard @host.list_directory(attempts) is [id] else { fail("missing attempt") }
  let original = "\{attempts}/\{id}"
  @debug.assert_eq(cli([binary, "reduce", original, "65"]), 1)
  @debug.assert_eq(cli([binary, "reduce", original, "4"]), 0)
  let saved = @artifacts.load_spore(directory)
  let stale = { ..saved, generation: None, }
  @fs.write_file("\{directory}/case.json", stale.to_json().stringify())
  @debug.assert_eq(cli([binary, "reduce", original, "4"]), 1)
  @debug.assert_eq(cli([binary, "replay", original]), 2)
  @fs.write_file("\{original}/main.sp", "wrong input")
  @debug.assert_eq(cli([binary, "replay", original]), 1)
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
