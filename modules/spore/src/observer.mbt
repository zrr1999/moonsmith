///|
pub(all) enum Reply {
  Value(String)
  Unsupported
  GraphLimit
  StepLimit
  Rejected
  EvaluationError(String)
  Invalid
} derive(Eq, @debug.Debug, ToJson)

///|
pub extend Reply with Eq::{equal, not_equal}

///|
pub extend Reply with @debug.Debug::{to_repr}

///|
pub extend Reply with ToJson::{to_json}

///|
pub fn request(source : String) -> String {
  let input : Json = {
    "stage": "dynamic",
    "source": source,
    "bindings": ["main"],
  }
  input.stringify() + "\n"
}

///|
pub fn Ty::reply(self : Ty, stdout : String) -> Reply {
  guard stdout.strip_suffix("\n") is Some(line) &&
    !line.contains("\n") &&
    !line.contains("\r") else {
    return Invalid
  }
  let json = @json.parse(line, reject_duplicate_keys=true) catch {
    _ => return Invalid
  }
  guard json is Object(obj) else { return Invalid }
  if obj.get("parse") is Some(False) || obj.get("ok") is Some(False) {
    return Rejected
  }
  guard obj.get("parse") is Some(True) &&
    obj.get("ok") is Some(True) &&
    !obj.contains("error") &&
    obj.get("types") is Some(Object(types)) &&
    types.get("main") is Some(String(ty)) &&
    obj.get("values") is Some(Object(values)) &&
    obj.get("errors") is Some(Object(errors)) else {
    return Invalid
  }
  match obj.get("unsupported") {
    None | Some(Array([])) => ()
    Some(Array([String("main")])) if values.is_empty() && errors.is_empty() =>
      return Unsupported
    _ => return Invalid
  }
  if !errors.is_empty() {
    guard values.is_empty() &&
      errors.length() == 1 &&
      errors.get("main") is Some(String(message)) else {
      return Invalid
    }
    return match message {
      "bootstrap graph exceeds 128 terms" => GraphLimit
      "bootstrap step limit exhausted" => StepLimit
      _ => EvaluationError(message)
    }
  }
  guard (ty == self.source() || ty == "() -> \{self.source()}") &&
    values.length() == 1 &&
    values.get("main") is Some(String(value)) &&
    self.normalize_output(value + "\n") is Some(normalized) else {
    return Invalid
  }
  Value(normalized)
}

///|
pub fn Ty::normalize(self : Ty, stdout : String, observer~ : Bool) -> String? {
  if !observer {
    return self.normalize_output(stdout)
  }
  match self.reply(stdout) {
    Value(value) => Some(value)
    _ => None
  }
}

///|
pub fn Ty::inject(self : Ty, stdout : String, observer~ : Bool) -> String? {
  guard self.normalize(stdout, observer~) is Some(value) else { return None }
  let changed = match value {
    "true\n" => "false"
    "false\n" => "true"
    "0\n" => "1"
    _ => "0"
  }
  if !observer {
    return Some(changed + "\n")
  }
  let json = @json.parse(stdout) catch { _ => return None }
  guard json is Object(obj) else { return None }
  obj["values"] = { "main": changed }
  Some(json.stringify() + "\n")
}
