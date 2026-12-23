///|
pub async fn create_spore(
  base : String,
  case : @contracts.SourceCase,
) -> String {
  save_materials(base, case.to_json(), [("original.sp", case.source)])
}

///|
pub async fn load_spore(directory : String) -> @contracts.SourceCase {
  let case : @contracts.SourceCase = @json.from_json(
    @json.parse(@host.read_text("\{directory}/case.json")),
  )
  guard case.format_version == 4 && case.language == "spore" else {
    fail("unsupported Spore case format")
  }
  verify_materials(directory, [("original.sp", case.source)])
  case
}

///|
pub async fn load_spore_attempt(
  input : String,
) -> (String, @contracts.SourceCase, @contracts.DifferentialAttempt) {
  let directory = @host.canonical("\{input}/../..")
  guard @host.canonical("\{input}/..") == "\{directory}/attempts" else {
    fail("not a Spore attempt directory")
  }
  let case = load_spore(directory)
  let attempt : @contracts.DifferentialAttempt = @json.from_json(
    @json.parse(@host.read_text("\{input}/attempt.json")),
  )
  guard attempt.format_version == case.format_version &&
    attempt.result_protocol == case.result_protocol &&
    attempt.configurations == case.configurations &&
    attempt.injected == case.injected &&
    @host.read_text("\{input}/main.sp") == attempt.source else {
    fail("Spore attempt does not match saved material")
  }
  (directory, case, attempt)
}

///|
pub async fn save_observer_replies(
  directory : String,
  revision : String,
  replies : Map[String, Json],
) -> Unit {
  let record : Json = {
    "format_version": 1,
    "declared_revision": revision,
    "binding": "main",
    "raw_outcomes": Json::object(replies),
  }
  @host.write_new("\{directory}/observer.json", record.stringify())
}

///|
pub async fn save_spore_reduction(
  selected : String,
  first : String,
  second : String,
  progress : @contracts.ReductionProgress,
) -> Unit {
  let record : Json = {
    "format_version": 4,
    "selected_attempt": selected,
    "first_configuration": first,
    "second_configuration": second,
    "progress": progress.to_json(),
  }
  @host.write_new(
    "\{progress.original_attempt}/reduction.json",
    record.stringify(),
  )
}
