///|
pub(all) struct CheckSource {
  name : String
  source : String
} derive(ToJson, @json.FromJson)

///|
pub(all) struct CheckCase {
  id : String
  rules : Array[String]
  shape : Json?
  expect_accept : Bool
  expected_types : Map[String, String]
  context : Map[String, String]
  members : Array[CheckSource]
} derive(ToJson, @json.FromJson)

///|
pub extend CheckSource with ToJson::{to_json}

///|
pub extend CheckSource with @json.FromJson::{from_json}

///|
pub extend CheckCase with ToJson::{to_json}

///|
pub extend CheckCase with @json.FromJson::{from_json}
