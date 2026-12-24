///|
priv struct SavedChecks {
  format_version : Int32
  language : String
  with_observer : Bool
  input : @contracts.CheckCase
} derive(ToJson, @json.FromJson)

///|
fn check_sources(input : @contracts.CheckCase) -> Array[(String, String)] {
  input.members.mapi((i, item) => ("original-\{i}.sp", item.source))
}

///|
pub async fn create_spore_checks(
  base : String,
  input : @contracts.CheckCase,
  with_observer~ : Bool,
) -> String {
  let record : SavedChecks = {
    format_version: 5,
    language: "spore",
    with_observer,
    input,
  }
  save_materials(base, ToJson::to_json(record), check_sources(input))
}

///|
pub async fn load_spore_checks(
  directory : String,
  with_observer~ : Bool,
) -> @contracts.CheckCase {
  let record : SavedChecks = @json.from_json(
    @json.parse(
      @host.read_text("\{directory}/case.json"),
      reject_duplicate_keys=true,
    ),
  )
  guard record.format_version == 5 && record.language == "spore" else {
    fail("unsupported static Spore case")
  }
  guard record.with_observer == with_observer else {
    fail("static observer plan does not match saved case")
  }
  verify_materials(directory, check_sources(record.input))
  record.input
}
