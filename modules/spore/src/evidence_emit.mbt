///|
fn Predicate::source(self : Predicate, i : Int32) -> String {
  match self {
    Boolean => "b\{i}"
    Pair => "b\{i}, c\{i}"
    Nonzero => "Int.is_nonzero(x\{i})"
  }
}

///|
fn Predicate::parameters(self : Predicate, i : Int32) -> String {
  match self {
    Boolean => "b\{i}: Bool"
    Pair => "b\{i}: Bool, c\{i}: Bool"
    Nonzero => "x\{i}: Int"
  }
}

///|
fn Contradiction::source(self : Contradiction, closed : String) -> String {
  match self {
    Literal => "false"
    NonzeroZero => "Int.is_nonzero(0)"
    LessSelf => "(\{closed}) < (\{closed})"
    DifferentSelf => "(\{closed}) != (\{closed})"
  }
}

///|
fn Goal::source(self : Goal) -> String {
  match self {
    Holds(predicate, i) => "when (\{predicate.source(i)})"
    Refutes(predicate, i) => "when (\{predicate.source(i)}) -> Empty"
    Empty => "Empty"
  }
}

///|
fn Goal::expanded(self : Goal) -> String {
  match self {
    Holds(predicate, i) => "(if \{predicate.source(i)} { Unit } else { Empty })"
    Refutes(predicate, i) =>
      "(if \{predicate.source(i)} { Unit } else { Empty }) -> Empty"
    Empty => "(if false { Unit } else { Empty })"
  }
}

///|
fn Proof::source(self : Proof, next : Int32) -> String {
  match self {
    Local(i) => "h\{i}"
    Infer => "_"
    Block(inner) => "{ \{inner.source(next)} }"
    Copy(i, body) => "{ let h\{next} = h\{i}; \{body.source(next + 1)} }"
  }
}

///|
fn Probe::parameters(self : Probe) -> String {
  let params = []
  for i, frame in self.path {
    match frame {
      Parameter(subject, erased~) => {
        if i == subject {
          params.push("x\{i}: Int")
        }
        let marker = if erased { "erased " } else { "" }
        params.push("\{marker}h\{i}: \{Goal::Holds(Nonzero, subject).source()}")
      }
      Success(predicate) | Failure(predicate) =>
        params.push(predicate.parameters(i))
      Guard => params.push("d\{i}: Int")
      Anonymous => params.push("x\{i}: Int")
      Impossible(_) | Alias(_) => ()
    }
  }
  if self.target is (Holds(predicate, subject) | Refutes(predicate, subject)) &&
    subject == self.path.length() {
    params.push(predicate.parameters(subject))
  }
  params.join(", ")
}

///|
fn Probe::emit(
  self : Probe,
  proof : Proof,
  value : Expr,
  fallback : Expr,
  version : EvidenceVersion,
  selected : Int32?,
) -> String {
  let result = if self.capture_after is Some(_) { "n" } else { value.source() }
  let ty = if version is EvidenceV3 && proof is Block(_) {
    self.target.expanded()
  } else {
    self.target.source()
  }
  let term = proof.source(self.path.length())
  let binding = "let e: \{ty} = \{term};"
  let mut body = match self.consumer {
    Bind => "\{binding} \{result}"
    Eliminate => "\{binding} let z: Int = match e {}; z"
    Forward => "((erased p: \{ty}) => \{result})(\{term})"
    Quotient | Remainder => {
      let op = if self.consumer is Quotient { "/" } else { "%" }
      let divisor = if self.target is Holds(Nonzero, i) { "x\{i}" } else { "0" }
      "\{binding} (\{result}) \{op} \{divisor}"
    }
  }
  let other = fallback.source()
  for i = self.path.length() - 1; i >= 0; i = i - 1 {
    if self.capture_after == Some(i) {
      body = "((n: Int) => { \{body} })(\{value.source()})"
    }
    body = match self.path[i] {
      Parameter(_, ..) => body
      Alias(j) => "let h\{i} = h\{j}; \{body}"
      Success(predicate) =>
        "if h\{i}: (\{predicate.source(i)}) { \{body} } else { \{other} }"
      Failure(predicate) =>
        "if h\{i}: (\{predicate.source(i)}) { \{other} } else { \{body} }"
      Impossible(reason) =>
        "if h\{i}: (\{reason.source(other)}) { \{body} } else { \{other} }"
      Guard | Anonymous => {
        let condition = Predicate::Nonzero.source(i)
        let arm = "let h\{i}: when (\{condition}) = _; \{body}"
        if self.path[i] is Guard {
          "match d\{i} { let x\{i} when \{condition} => { \{arm} }, _ => \{other} }"
        } else if version is EvidenceV3 && proof is Copy(_, _) {
          "let ok\{i} = nonzero(x\{i}); if ok\{i} { \{arm} } else { \{other} }"
        } else {
          "if nonzero(x\{i}) { \{arm} } else { \{other} }"
        }
      }
    }
  }
  if selected is Some(j) {
    body = "let picked: Int.NonZero = x0; let law: picked.valid ~= h\{j} = refl(h\{j}); \{body}"
  }
  let helper = if self.path.any(frame => frame is Anonymous) {
    "fn nonzero(x: Int) -> Bool { Int.is_nonzero(x) }\n"
  } else {
    ""
  }
  "\{helper}fn probe(\{self.parameters()}) -> Int { \{body} }\n"
}
