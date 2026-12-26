///|
/// A standalone source file needs no module manifests. Imported cases have no generator.
pub(all) struct SourceCase {
  format_version : Int32
  language : String
  generation : GenerationRecord?
  source : String
  result_protocol : String
  configurations : Array[String]
  build_timeout_ms : Int32
  run_timeout_ms : Int32
  injected : Bool
} derive(ToJson, @json.FromJson)

///|
pub extend SourceCase with ToJson::{to_json}

///|
pub extend SourceCase with @json.FromJson::{from_json}
