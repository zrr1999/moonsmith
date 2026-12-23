///|
pub fn Ty::protocol(self : Ty, observer~ : Bool = false) -> String? {
  match self {
    Int =>
      Some(
        if observer {
          "spore-main-int-jsonl-v1"
        } else {
          "spore-int-line-v1"
        },
      )
    Bool =>
      Some(
        if observer {
          "spore-main-bool-jsonl-v1"
        } else {
          "spore-bool-line-v1"
        },
      )
    Arrow(_, _) => None
  }
}

///|
pub fn parse_protocol(protocol : String, observer~ : Bool = false) -> Ty? {
  [Ty::Int, Bool]
  .iter()
  .find_first(ty => ty.protocol(observer~) == Some(protocol))
}

///|
// Validate the spelling directly: casting to a machine integer loses valid observations.
pub fn Ty::normalize_output(self : Ty, stdout : String) -> String? {
  match self {
    Bool =>
      if stdout == "true\n" || stdout == "false\n" {
        Some(stdout)
      } else {
        None
      }
    Arrow(_, _) => None
    Int => {
      if stdout == "0\n" {
        return Some(stdout)
      }
      guard stdout.strip_suffix("\n") is Some(text) else { return None }
      let digits = text.strip_prefix("-").unwrap_or(text)
      guard !digits.is_empty() && !digits.has_prefix("0") else { return None }
      for c in digits {
        guard c >= '0' && c <= '9' else { return None }
      }
      Some(stdout)
    }
  }
}
