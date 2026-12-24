///|
/// The subject and target type stay fixed within a group. Only the proof term varies.
pub fn evidence_group(seed : Int32) -> @contracts.CheckCase {
  let n = seed >> 3
  let number = if n < 0 { "(\{n})" } else { n.to_string() }
  let op = if (n & 1) == 0 { "%" } else { "/" }
  let predicate = if (n & 2) == 0 { "Int.is_nonzero" } else { "nonzero" }
  let helper = if predicate == "nonzero" {
    "fn nonzero(x: Int) -> Bool { Int.is_nonzero(x) }\n"
  } else {
    ""
  }
  let family = seed & 7
  let (rule, prefix, suffix) = match family {
    0 =>
      (
        "S-if",
        "fn probe(b: Bool) -> Int { if h: b { let e: when (b) = ",
        "; \{number} } else { 7 } }",
      )
    1 | 2 => {
      let args = if family == 1 { "d: Int" } else { "d: Int, other: Int" }
      let subject = if family == 1 { "d" } else { "other" }
      (
        "S-integer-division",
        "\{helper}fn use(d: Int, erased p: when (\{predicate}(d))) -> Int { \{number} \{op} d }\nfn probe(\{args}) -> Int { if h: \{predicate}(\{subject}) { use(d, ",
        ") } else { 7 } }",
      )
    }
    3 =>
      (
        "S-if",
        "fn probe(a: Bool, b: Bool) -> Int { if h: (a, b) { let e: when (a, b) = ",
        "; \{number} } else { 7 } }",
      )
    4 =>
      (
        "S-if",
        "fn probe(b: Bool) -> Int { if h: b { 7 } else { let e: when (b) -> Empty = ",
        "; \{number} } }",
      )
    5 =>
      (
        "S-erased-parameter",
        "\{helper}fn probe(k: Int, erased h: when (\{predicate}(k))) -> Int { let e: when (\{predicate}(k)) = ",
        "; \{number} }",
      )
    6 =>
      (
        "S-match",
        "\{helper}fn probe(d: Int) -> Int { match d { let k when \{predicate}(k) => { let h: when (\{predicate}(k)) = _; let e: when (\{predicate}(k)) = ",
        "; \{number} \{op} k }, _ => 7 } }",
      )
    _ => {
      let condition = match n & 3 {
        0 => "false"
        1 => "\{number} != \{number}"
        2 => "\{number} < \{number}"
        _ => "Int.is_nonzero(0)"
      }
      (
        "S-if",
        "fn main() -> Int { if h: \{condition} { let e: Empty = ",
        "; \{9 + n} } else { 7 } }",
      )
    }
  }
  let members : Array[@contracts.CheckSource] = []
  for
    (name, proof) in [
      ("explicit", "h"),
      ("inferred", "_"),
      ("block", "{ h }"),
      ("alias-inferred", "{ let copy = h; _ }"),
    ] {
    members.push({ name, source: prefix + proof + suffix + "\n", })
  }
  {
    id: "spore-evidence-v1/\{seed}",
    rules: ["S-condition-evidence", "S-holes", rule],
    expect_accept: family != 2 && family != 5,
    expected_types: {},
    context: {},
    members,
  }
}
