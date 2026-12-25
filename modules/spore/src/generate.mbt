///|
pub(all) enum Generator {
  ScalarV1
  GuardsV1
  GuardsV2
}

///|
pub fn Generator::identifier(self : Generator) -> String {
  match self {
    ScalarV1 => "spore-scalar-v1"
    GuardsV1 => "spore-guards-v1"
    GuardsV2 => "spore-guards-v2"
  }
}

///|
pub fn parse_generator(name : String) -> Generator raise {
  for generator in [ScalarV1, GuardsV1, GuardsV2] {
    if generator.identifier() == name {
      return generator
    }
  }
  fail("unknown Spore generator: \{name}")
}

///|
fn arithmetic(rng : @random.Rand) -> Op {
  match rng.int(limit=3) {
    0 => Add
    1 => Sub
    _ => Mul
  }
}

///|
fn literal(rng : @random.Rand) -> Expr {
  let bits = [4, 32, 64, 128, 257][rng.int(limit=5)]
  let value = rng.bigint(bits)
  Num(if rng.boolean() { value } else { -value })
}

///|
// Slots below `scope` are integer locals. A function parameter is visible only in its body.
fn grow(rng : @random.Rand, ty : Ty, scope : Int32, nodes : Int32) -> Expr {
  if nodes < 3 {
    if ty == Bool {
      return Flag(rng.boolean())
    }
    if scope > 0 && rng.boolean() {
      return Var(rng.int(limit=scope))
    }
    return literal(rng)
  }
  let left = 1 + rng.int(limit=nodes - 2)
  let right = nodes - 1 - left
  match rng.int(limit=6) {
    0 if right >= 2 => {
      let yes = 1 + rng.int(limit=right - 1)
      Branch(
        grow(rng, Bool, scope, left),
        grow(rng, ty, scope, yes),
        grow(rng, ty, scope, right - yes),
      )
    }
    1 =>
      Let(scope, grow(rng, Int, scope, left), grow(rng, ty, scope + 1, right))
    2 if left >= 2 =>
      Call(
        Lambda(scope, Int, grow(rng, ty, scope + 1, left - 1)),
        grow(rng, Int, scope, right),
      )
    _ => {
      let op : Op = if ty == Int {
        arithmetic(rng)
      } else if rng.boolean() {
        Less
      } else {
        Equal
      }
      Binary(op, grow(rng, Int, scope, left), grow(rng, Int, scope, right))
    }
  }
}

///|
// Reserve the skeleton before distributing the remaining nodes to typed holes.
fn root(rng : @random.Rand, nodes : Int32) -> Expr {
  if nodes < 16 {
    return grow(rng, Int, 0, nodes)
  }
  let initial = literal(rng)
  let closure = Expr::Lambda(2, Int, Binary(arithmetic(rng), Var(0), Var(2)))
  let body : Expr = match rng.int(limit=5) {
    // Capture the old x0, then pass its replacement through the same closure twice.
    0 =>
      Let(
        1,
        closure,
        Let(
          0,
          grow(rng, Int, 1, nodes - 15),
          Binary(arithmetic(rng), Call(Var(1), Var(0)), Call(Var(1), Var(0))),
        ),
      )
    1 =>
      Call(
        Lambda(
          1,
          Arrow(Int, Int),
          Call(Var(1), Call(Var(1), grow(rng, Int, 1, nodes - 12))),
        ),
        closure,
      )
    2 => {
      let a = 1 + rng.int(limit=nodes - 10)
      let curried = Expr::Lambda(
        1,
        Int,
        Lambda(2, Int, Binary(Sub, Var(1), Var(2))),
      )
      Call(
        Call(curried, grow(rng, Int, 1, a)),
        grow(rng, Int, 1, nodes - 9 - a),
      )
    }
    3 => grow(rng, Bool, 1, nodes - 2)
    _ => grow(rng, Int, 1, nodes - 2)
  }
  Let(0, initial, body)
}

///|
fn guarded(
  rng : @random.Rand,
  nodes : Int32,
  forms : Array[DivisorGuard],
) -> Expr {
  let form = forms[rng.int(limit=forms.length())]
  let op : Division = if rng.boolean() { Quotient } else { Remainder }
  let a = 1 + rng.int(limit=nodes - 3)
  let b = 1 + rng.int(limit=nodes - a - 2)
  let numerator = if a >= 4 && rng.boolean() {
    guarded(rng, a, forms)
  } else {
    grow(rng, Int, 0, a)
  }
  // A random wide divisor almost never exercises the fallback.
  let divisor = if rng.int(limit=4) == 0 {
    Num(0N)
  } else {
    grow(rng, Int, 0, b)
  }
  DivOr(form, op, numerator, divisor, grow(rng, Int, 0, nodes - a - b - 1))
}

///|
fn Expr::children(self : Expr) -> Array[Expr] {
  match self {
    Num(_) | Flag(_) | Var(_) => []
    Lambda(_, _, body) => [body]
    Binary(_, a, b) | Call(a, b) | Let(_, a, b) => [a, b]
    Branch(c, a, b) | DivOr(_, _, c, a, b) => [c, a, b]
  }
}

///|
fn Expr::shape(self : Expr) -> (Int32, Int32) {
  let mut nodes = 1
  let mut depth = 0
  for child in self.children() {
    let (size, height) = child.shape()
    nodes += size
    depth = depth.max(height + 1)
  }
  (nodes, depth)
}

///|
fn seed_stream(seed : Int32) -> @random.Rand {
  let bytes = Bytes::makei(32, i => {
    if i < 4 {
      (seed >> (i * 8)).to_byte()
    } else {
      0
    }
  })
  @random.Rand::chacha8(seed=bytes)
}

///|
pub fn synthesize(
  seed : Int32,
  max_nodes~ : Int32,
  generator~ : Generator = ScalarV1,
) -> (Program, @contracts.GenerationRecord) raise {
  guard max_nodes >= 1 && max_nodes <= 96 else {
    fail("Spore node budget must be between 1 and 96")
  }
  let rng = seed_stream(seed)
  let body = match generator {
    ScalarV1 => root(rng, max_nodes)
    GuardsV1 | GuardsV2 if max_nodes < 4 =>
      fail("guarded Spore division requires at least 4 nodes")
    GuardsV1 =>
      guarded(rng, max_nodes, [
        ZeroPattern,
        NamedCondition,
        TupleBinding,
        GuardedArm,
      ])
    GuardsV2 =>
      guarded(rng, max_nodes, [
        ZeroPattern,
        NamedCondition,
        TupleSubject,
        GuardedArm,
        PredicateAlias,
        InductorAlias,
      ])
  }
  guard body.check() is Some(program) else {
    fail("ill-typed Spore program at seed \{seed}")
  }
  let (nodes, depth) = body.shape()
  guard nodes <= max_nodes else {
    fail("Spore node budget exceeded at seed \{seed}")
  }
  (
    program,
    {
      generator: generator.identifier(),
      seed,
      max_nodes,
      max_depth: max_nodes - 1,
      max_attempts: 1,
      construction_attempts: 1,
      nodes,
      depth,
    },
  )
}
