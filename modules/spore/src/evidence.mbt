///|
priv enum Predicate {
  Boolean
  Pair
  Nonzero
} derive(Eq, ToJson)

///|
priv enum Goal {
  Holds(Predicate, Int32)
  Refutes(Predicate, Int32)
  Empty
} derive(Eq, ToJson)

///|
priv enum Contradiction {
  Literal
  NonzeroZero
  LessSelf
  DifferentSelf
} derive(ToJson)

///|
// Each frame introduces one proof on the path to the use, never in its sibling.
priv enum Frame {
  Parameter(Int32, erased~ : Bool)
  Success(Predicate)
  Failure(Predicate)
  Impossible(Contradiction)
  Anonymous
  Guard
  Alias(Int32)
} derive(ToJson)

///|
priv struct Evidence {
  goal : Goal
  origin : Int32
  erased : Bool
}

///|
fn Frame::introduce(self : Frame, scope : Array[Evidence]) -> Evidence {
  let i = scope.length()
  let goal = match self {
    Alias(j) => return scope[j]
    Parameter(subject, erased~) =>
      return { goal: Holds(Nonzero, subject), origin: i, erased, }
    Success(predicate) => Holds(predicate, i)
    Failure(predicate) => Refutes(predicate, i)
    Impossible(_) => Empty
    Guard | Anonymous => Holds(Nonzero, i)
  }
  { goal, origin: i, erased: false, }
}

///|
pub(all) enum EvidenceVersion {
  EvidenceV2
  EvidenceV3
}

///|
fn EvidenceVersion::select(
  self : EvidenceVersion,
  scope : Array[Evidence],
  goal : Goal,
  erased~ : Bool,
) -> Int32? {
  let mut found = None
  for fact in scope {
    if fact.goal == goal && (!fact.erased || erased) {
      if self is EvidenceV3 {
        return Some(fact.origin)
      }
      if found is Some(origin) && origin != fact.origin {
        return None
      }
      found = Some(fact.origin)
    }
  }
  found
}

///|
priv enum Proof {
  Local(Int32)
  Infer
  Block(Proof)
  Copy(Int32, Proof)
}

///|
fn Proof::checks(
  self : Proof,
  scope : Array[Evidence],
  goal : Goal,
  erased~ : Bool,
  version~ : EvidenceVersion = EvidenceV3,
) -> Bool {
  match self {
    Local(i) => scope[i].goal == goal && (erased || !scope[i].erased)
    Infer => version.select(scope, goal, erased~) is Some(_)
    Block(inner) => inner.checks(scope, goal, erased~, version~)
    Copy(i, inner) => {
      guard erased || !scope[i].erased else { return false }
      let extended = scope.copy()
      extended.push(scope[i])
      inner.checks(extended, goal, erased~, version~)
    }
  }
}

///|
priv enum Use {
  Bind
  Eliminate
  Forward
  Quotient
  Remainder
} derive(ToJson)

///|
priv struct Probe {
  path : Array[Frame]
  witness : Int32
  target : Goal
  consumer : Use
  capture_after : Int32?
} derive(ToJson)

///|
fn Probe::accepts(
  self : Probe,
  scope : Array[Evidence],
  proof : Proof,
  version : EvidenceVersion,
) -> Bool {
  guard proof.checks(
    scope,
    self.target,
    erased=self.consumer is Forward,
    version~,
  ) else {
    return false
  }
  match self.consumer {
    Bind | Forward => true
    Eliminate => self.target == Empty
    // NonZero(0).valid reduces to Empty. Only v2 imposed a further veto.
    Quotient | Remainder =>
      (
        self.target is Holds(Nonzero, _) ||
        (version is EvidenceV3 && self.target == Empty)
      ) &&
      version.select(scope, self.target, erased=true) is Some(_)
  }
}

///|
fn grow_frame(rng : @random.Rand, scope : Array[Evidence]) -> Frame {
  let choices : Array[Frame] = [Guard, Anonymous]
  for predicate in [Predicate::Boolean, Pair, Nonzero] {
    choices.push(Success(predicate))
    choices.push(Failure(predicate))
  }
  if !scope.any(fact => fact.goal == Empty) {
    let contradictions = [
      Contradiction::Literal,
      NonzeroZero,
      LessSelf,
      DifferentSelf,
    ]
    choices.push(
      Impossible(contradictions[rng.int(limit=contradictions.length())]),
    )
  }
  if scope.is_empty() {
    choices.push(Parameter(0, erased=true))
    choices.push(Parameter(0, erased=false))
  }
  for j, fact in scope {
    if !fact.erased {
      choices.push(Alias(j))
    }
  }
  choices[rng.int(limit=choices.length())]
}

///|
fn grow_probe(rng : @random.Rand) -> (Probe, Array[Evidence]) {
  let path : Array[Frame] = []
  let scope = []
  let depth = 1 + rng.int(limit=6)
  for i = 0; i < depth; i = i + 1 {
    let frame = if path is [Parameter(0, erased=false)] && rng.boolean() {
      Parameter(0, erased=false)
    } else {
      grow_frame(rng, scope)
    }
    path.push(frame)
    scope.push(frame.introduce(scope))
  }
  let witness = rng.int(limit=depth)
  // A fresh parameter at index depth has no facts, even in a nested scope.
  let target = match scope[witness].goal {
    Holds(predicate, _) if rng.int(limit=4) == 0 => Holds(predicate, depth)
    Refutes(predicate, _) if rng.int(limit=4) == 0 => Refutes(predicate, depth)
    goal => goal
  }
  let consumer : Use = match target {
    Empty if rng.int(limit=4) != 0 => Eliminate
    Holds(Nonzero, _) if scope[witness].erased && rng.boolean() => Forward
    Holds(Nonzero, _) | Empty =>
      if rng.boolean() {
        Quotient
      } else {
        Remainder
      }
    _ => Bind
  }
  let capture_after = if rng.boolean() {
    Some(witness + rng.int(limit=depth - witness))
  } else {
    None
  }
  ({ path, witness, target, consumer, capture_after, }, scope)
}

///|
fn Probe::rules(self : Probe) -> Array[String] {
  let rules = ["S-condition-evidence", "S-holes", "S-bind", "S-eq-refl"]
  if self.path.any(frame => {
      frame is (Success(_) | Failure(_) | Impossible(_) | Anonymous)
    }) {
    rules.push("S-if")
  }
  if self.consumer is Eliminate || self.path.any(frame => frame is Guard) {
    rules.push("S-match")
  }
  if self.consumer is Forward ||
    self.path.any(frame => frame is Parameter(_, erased=true)) {
    rules.push("S-erased-parameter")
  }
  if self.consumer is (Quotient | Remainder) {
    rules.push("S-integer-division")
  }
  rules
}

///|
pub fn evidence_group(
  seed : Int32,
  version~ : EvidenceVersion = EvidenceV3,
) -> @contracts.CheckCase raise {
  let rng = seed_stream(seed)
  let (probe, scope) = grow_probe(rng)
  let explicit = Proof::Local(probe.witness)
  let mut block = explicit
  let mut copied = Proof::Infer
  for i = rng.int(limit=3); i >= 0; i = i - 1 {
    block = Block(block)
    copied = Copy(
      if i == 0 {
        probe.witness
      } else {
        scope.length() + i - 1
      },
      copied,
    )
  }
  let value = grow(rng, Int, 0, 7)
  let fallback = grow(rng, Int, 0, 4)
  let expect_accept = probe.accepts(scope, explicit, version)
  let selected = if version is EvidenceV3 &&
    probe.path is [Parameter(0, ..), Parameter(0, ..), ..] {
    version.select(scope, Holds(Nonzero, 0), erased=true)
  } else {
    None
  }
  let members : Array[@contracts.CheckSource] = []
  for
    (name, proof) in [
      ("explicit", explicit),
      ("inferred", Infer),
      ("block", block),
      ("alias-inferred", copied),
    ] {
    guard probe.accepts(scope, proof, version) == expect_accept else {
      fail("incompatible Spore proof variants at seed \{seed}")
    }
    let source = probe.emit(proof, value, fallback, version, selected)
    members.push({ name, source, })
  }
  let rules = probe.rules()
  let generator = match version {
    EvidenceV2 => "spore-evidence-v2"
    EvidenceV3 => {
      rules.push("S-refinement")
      "spore-evidence-v3"
    }
  }
  {
    id: "\{generator}/\{seed}",
    rules,
    shape: Some(ToJson::to_json(probe)),
    expect_accept,
    expected_types: {},
    context: {},
    members,
  }
}
