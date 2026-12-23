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
