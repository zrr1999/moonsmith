///|
test "dynamic requests carry the unmodified source and binding but no answer" {
  let source = "fn main() -> Int { let s = \"x\"; 7 }\n"
  let expected : Json = {
    "source": source,
    "bindings": ["main"],
    "stage": "dynamic",
  }
  let input = request(source)
  assert_true(input.strip_suffix("\n") is Some(line) && !line.contains("\n"))
  assert_true(@json.parse(input) == expected)
  for ty in [Ty::Int, Bool] {
    let protocol = ty.protocol(observer=true).unwrap()
    @debug.assert_eq(parse_protocol(protocol, observer=true), Some(ty))
    @debug.assert_eq(parse_protocol(protocol), None)
    @debug.assert_eq(
      parse_protocol(ty.protocol().unwrap(), observer=true),
      None,
    )
  }
}

///|
test "only a single canonical scalar for main is comparable" {
  let wide =
    #|{"ok":true,"parse":true,"types":{"main":"() -> Int"},"values":{"main":"-18446744073709551617"},"errors":{}}
  @debug.assert_eq(Ty::Int.reply(wide + "\n"), Value("-18446744073709551617\n"))
  @debug.assert_eq(Ty::Bool.reply(wide + "\n"), Invalid)
  let prefix =
    #|{"ok":true,"parse":true,"types":{"main":"Int"},"errors":{},
  for
    line in [
      wide,
      wide + "\r\n",
      wide + "\n" + wide + "\n",
      "[]\n",
      "{}\n",
      "{\n",
      prefix + "\"values\":{\"main\":\"-0\"}}\n",
      prefix + "\"values\":{\"other\":\"0\"}}\n",
      prefix + "\"values\":{\"main\":\"0\",\"main\":\"1\"}}\n",
      prefix + "\"values\":{\"main\":\"0\"},\"unsupported\":[\"main\"]}\n",
    ] {
    @debug.assert_eq(Ty::Int.reply(line), Invalid)
    @debug.assert_eq(Ty::Int.inject(line, observer=true), None)
  }
}

///|
test "rejections, unsupported bindings and exhausted evaluator budgets are distinct non-values" {
  @debug.assert_eq(Ty::Int.reply("{\"parse\":false}\n"), Rejected)
  @debug.assert_eq(Ty::Int.reply("{\"parse\":true,\"ok\":false}\n"), Rejected)
  let prefix =
    #|{"parse":true,"ok":true,"types":{"main":"Int"},"values":{},
  @debug.assert_eq(
    Ty::Int.reply(prefix + "\"unsupported\":[\"main\"],\"errors\":{}}\n"),
    Unsupported,
  )
  for
    (error, reply) in [
      ("bootstrap graph exceeds 128 terms", Reply::GraphLimit),
      ("bootstrap step limit exhausted", StepLimit),
      ("other", EvaluationError("other")),
    ] {
    let line = prefix + "\"errors\":{\"main\":\"\{error}\"}}\n"
    @debug.assert_eq(Ty::Int.reply(line), reply)
    @debug.assert_eq(Ty::Int.normalize(line, observer=true), None)
  }
  @debug.assert_eq(
    Ty::Int.reply(prefix + "\"errors\":{\"other\":\"oops\"}}\n"),
    Invalid,
  )
}

///|
test "injection changes the Rust scalar, not its type or protocol" {
  for (input, output) in [("true", "false"), ("false", "true")] {
    let reply : Json = {
      "parse": true,
      "ok": true,
      "types": { "main": "Bool" },
      "values": { "main": input },
      "errors": Json::empty_object(),
    }
    let changed = Ty::Bool
      .inject(reply.stringify() + "\n", observer=true)
      .unwrap()
    @debug.assert_eq(Ty::Bool.reply(changed), Value(output + "\n"))
    @debug.assert_eq(
      Ty::Bool.inject(input + "\n", observer=false),
      Some(output + "\n"),
    )
  }
}
