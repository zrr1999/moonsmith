///|
fn Expr::magnitude_bits(self : Expr) -> Int64 {
  match self {
    Num(n) => (if n < 0N { -n } else { n }).bit_length().to_int64()
    _ =>
      self
      .children()
      .fold(init=0L, (sum, child) => sum + child.magnitude_bits())
  }
}

///|
pub fn Program::cost(self : Program) -> @contracts.ReductionCost {
  let (nodes, _) = self.body.shape()
  // The emitter uses only ASCII, including for generated names and big integers.
  {
    nodes,
    integer_magnitude: self.body.magnitude_bits(),
    source_bytes: self.emit().length(),
  }
}

///|
pub fn Program::smaller(self : Program, other : Program) -> Bool {
  let a = self.cost()
  let b = other.cost()
  if a.nodes != b.nodes {
    return a.nodes < b.nodes
  }
  if a.integer_magnitude != b.integer_magnitude {
    return a.integer_magnitude < b.integer_magnitude
  }
  a.source_bytes < b.source_bytes
}

///|
fn Expr::uses(self : Expr, name : Int32) -> Bool {
  match self {
    Var(id) => id == name
    Let(id, value, body) => value.uses(name) || (id != name && body.uses(name))
    Lambda(id, _, body) => id != name && body.uses(name)
    _ => self.children().any(child => child.uses(name))
  }
}

///|
fn Expr::rewrites(self : Expr) -> Array[Expr] {
  let choices : Array[Expr] = []
  match self {
    Num(n) => {
      if n != 0N {
        choices.push(Num(0N))
      }
      if n < -1N || n > 1N {
        choices.push(Num(n / 2N))
      }
    }
    Flag(true) => choices.push(Flag(false))
    Flag(false) | Var(_) => ()
    Binary(op, a, b) => {
      choices.push(a)
      choices.push(b)
      match op {
        Equal | Less => choices.push(Flag(false))
        _ => choices.push(Num(0N))
      }
      for x in a.rewrites() {
        choices.push(Binary(op, x, b))
      }
      for x in b.rewrites() {
        choices.push(Binary(op, a, x))
      }
    }
    DivOr(form, op, n, d, fallback) => {
      choices.push(n)
      choices.push(d)
      choices.push(fallback)
      for x in n.rewrites() {
        choices.push(DivOr(form, op, x, d, fallback))
      }
      for x in d.rewrites() {
        choices.push(DivOr(form, op, n, x, fallback))
      }
      for x in fallback.rewrites() {
        choices.push(DivOr(form, op, n, d, x))
      }
    }
    Branch(c, a, b) => {
      choices.push(a)
      choices.push(b)
      for x in c.rewrites() {
        choices.push(Branch(x, a, b))
      }
      for x in a.rewrites() {
        choices.push(Branch(c, x, b))
      }
      for x in b.rewrites() {
        choices.push(Branch(c, a, x))
      }
    }
    Let(id, value, body) => {
      // Even a well-typed body could silently rebind references to a shadowed outer name.
      if !body.uses(id) {
        choices.push(body)
      }
      choices.push(value)
      for x in value.rewrites() {
        choices.push(Let(id, x, body))
      }
      for x in body.rewrites() {
        choices.push(Let(id, value, x))
      }
    }
    Lambda(id, ty, body) => {
      choices.push(Lambda(id, ty, Var(id)))
      for x in body.rewrites() {
        choices.push(Lambda(id, ty, x))
      }
    }
    Call(callee, argument) => {
      if callee is Lambda(id, _, body) && !body.uses(id) {
        choices.push(body)
      }
      choices.push(argument)
      choices.push(Num(0N))
      choices.push(Flag(false))
      for x in callee.rewrites() {
        choices.push(Call(x, argument))
      }
      for x in argument.rewrites() {
        choices.push(Call(callee, x))
      }
    }
  }
  choices
}

///|
pub fn Program::candidates(self : Program) -> Array[Program] {
  let seen : Map[String, Unit] = Map([])
  let candidates = []
  for expr in self.body.rewrites() {
    guard expr.check() is Some(p) && p.result == self.result && p.smaller(self) else {
      continue
    }
    let source = p.emit()
    if !seen.contains(source) {
      seen[source] = ()
      candidates.push(p)
    }
  }
  candidates
}
