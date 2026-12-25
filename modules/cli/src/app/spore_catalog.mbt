///|
fn static_case(
  id : String,
  source : String,
  metadata : String,
  expect_accept : Bool,
) -> @contracts.CheckCase raise {
  guard !source.trim().is_empty() &&
    @toml.parse(metadata) is TomlTable(fields) &&
    fields.get("rules") is Some(TomlArray(ids)) &&
    !ids.is_empty() else {
    fail("expected a static Spore source and rules for \{id}")
  }
  let rules = ids.map(value => {
    guard value is TomlString(rule) && !rule.trim().is_empty() else {
      fail("invalid rule in \{id}")
    }
    rule
  })
  let expected_types : Map[String, String] = Map([])
  let context : Map[String, String] = Map([])
  for key, value in fields {
    match (key, value) {
      ("rules", _) => ()
      ("binding", TomlArray(bindings)) if expect_accept && !bindings.is_empty() =>
        for item in bindings {
          guard item is TomlTable(binding) &&
            binding.length() == 2 &&
            binding.get("name") is Some(TomlString(name)) &&
            !name.trim().is_empty() &&
            !expected_types.contains(name) &&
            binding.get("type") is Some(TomlString(ty)) &&
            !ty.trim().is_empty() else {
            fail("invalid static binding in \{id}")
          }
          expected_types[name] = ty
        }
      ("context", TomlTable(module_)) if module_.length() == 1 =>
        for kind, name in module_ {
          guard name is TomlString(text) else {
            fail("invalid module in \{id}")
          }
          context[kind] = text
        }
      // Contract choices are separate claims, not exceptions to static acceptance.
      ("requirement", TomlString("implementation-defined"))
      | ("choice", TomlString(_))
      | ("allowed", TomlArray(_))
      | ("consistency", TomlString(_)) => ()
      _ => fail("invalid static metadata \{key} in \{id}")
    }
  }
  {
    id,
    rules,
    shape: None,
    expect_accept,
    expected_types,
    context,
    members: [{ name: "source", source, }],
  }
}

///|
pub async fn spore_static_cases(
  directory : String,
) -> Array[@contracts.CheckCase] {
  let cases = []
  let seen : Map[String, Unit] = Map([])
  for kind in ["accept", "reject"] {
    let base = "\{directory}/\{kind}"
    let names = @host.list_directory(base).filter(name => !name.has_prefix("."))
    for file in names {
      if file.strip_suffix(".toml") is Some(stem) &&
        names.contains("\{stem}.sp") {
        continue
      }
      guard file.strip_suffix(".sp") is Some(stem) && !stem.is_empty() else {
        fail("unexpected static case file: \{file}")
      }
      let id = stem.to_owned()
      guard !seen.contains(id) else { fail("duplicate static case: \{id}") }
      seen[id] = ()
      cases.push(
        static_case(
          id,
          @host.read_text("\{base}/\{file}"),
          @host.read_text("\{base}/\{id}.toml"),
          kind == "accept",
        ),
      )
    }
  }
  guard !cases.is_empty() else { fail("no static Spore cases") }
  cases
}
