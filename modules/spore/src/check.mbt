///|
pub(all) enum CheckReply {
  Accepted(Map[String, String])
  Rejected(String)
  ParseError
  Invalid
  Failed(@contracts.ProcessStatus)
  UnsupportedContext
} derive(Eq, @debug.Debug, ToJson)

///|
pub extend CheckReply with Eq::{equal, not_equal}

///|
pub extend CheckReply with @debug.Debug::{to_repr}

///|
pub extend CheckReply with ToJson::{to_json}

///|
pub fn CheckReply::decision(self : CheckReply) -> Bool? {
  match self {
    Accepted(_) => Some(true)
    Rejected(_) => Some(false)
    _ => None
  }
}

///|
pub fn check_request(
  source : String,
  context : Map[String, String],
) -> String raise {
  let fields : Map[String, Json] = { "stage": "static", "source": Json(source) }
  for key, name in context {
    guard context.length() == 1 &&
      !name.trim().is_empty() &&
      (
        key == "user_module" ||
        (key == "standard_module" && ["builtin", "os", "task"].contains(name))
      ) else {
      fail("invalid Spore module context")
    }
    fields[key] = Json(name)
  }
  Json::object(fields).stringify() + "\n"
}

///|
fn check_cli(code : Int32, reply : Json) -> CheckReply {
  guard reply is Object(fields) else { return Invalid }
  match (code, fields.length(), fields) {
    (0, 2, { "status": String("ok"), "errors": Array([]), .. }) => Accepted({})
    (
      1,
      3,
      {
        "status": String("error"),
        "diagnostics": Array(diagnostics),
        "message": String(_),
        ..
      },
    ) => {
      guard diagnostics is [Object({ "code": String(first), .. }), ..] else {
        return Invalid
      }
      for diagnostic in diagnostics {
        guard diagnostic
          is Object(
            {
              "severity": String("error"),
              "code": String(name),
              "message": String(_),
              "primary_span": Object({ "file": String("main.sp"), .. }),
              ..
            }
          ) &&
          !name.trim().is_empty() else {
          return Invalid
        }
        if name == "parse-error" {
          return ParseError
        }
      }
      Rejected(first)
    }
    _ => Invalid
  }
}

///|
fn check_observer(reply : Json, standard : Bool) -> CheckReply {
  guard reply is Object(fields) else { return Invalid }
  match (fields.length(), fields) {
    (2, { "parse": False, "error": String(_), .. }) => ParseError
    (
      6,
      {
        "parse": True,
        "ok": False,
        "error": String(_),
        "code": String(code),
        "start": Number(_),
        "end": Number(_),
        ..
      },
    ) if !code.trim().is_empty() && code != "parse-error" => Rejected(code)
    (2, { "parse": True, "ok": True, .. }) if standard => Accepted({})
    (
      6,
      {
        "parse": True,
        "ok": True,
        "types": Object(types),
        "values": Object(values),
        "errors": Object(errors),
        "warnings": Array(_),
        ..
      },
    ) if !standard && values.is_empty() && errors.is_empty() => {
      let signatures : Map[String, String] = Map([])
      for name, ty in types {
        guard ty is String(text) && !text.is_empty() else { return Invalid }
        signatures[name] = text
      }
      Accepted(signatures)
    }
    _ => Invalid
  }
}

///|
pub fn check_reply(
  output : @contracts.Output,
  observer~ : Bool,
  standard~ : Bool = false,
) -> CheckReply {
  guard output.status is Exited(code) && (code == 0 || (!observer && code == 1)) else {
    return Failed(output.status)
  }
  guard output.stdout.strip_suffix("\n") is Some(text) && !text.contains("\r") else {
    return Invalid
  }
  let lines = text.split("\n").to_array()
  for i, line in lines {
    let reply = @json.parse(line, reject_duplicate_keys=true) catch {
      _ => return Invalid
    }
    if i + 1 == lines.length() {
      return if observer {
        check_observer(reply, standard)
      } else {
        check_cli(code, reply)
      }
    }
    // The public CLI emits a separate JSON line for each warning before its final status.
    guard !observer &&
      reply is Object(fields) &&
      fields.length() == 3 &&
      fields
      is {
        "severity": String("warning"),
        "message": String(_),
        "diagnostic": Object({ "severity": String("warning"), .. }),
        ..
      } else {
      return Invalid
    }
  }
  Invalid
}
