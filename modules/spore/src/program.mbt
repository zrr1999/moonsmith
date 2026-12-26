///|
pub(all) enum Ty {
  Int
  Bool
  Arrow(Ty, Ty)
} derive(Eq, @debug.Debug)

///|
pub extend Ty with Eq::{equal, not_equal}

///|
pub extend Ty with @debug.Debug::{to_repr}

///|
pub(all) enum Op {
  Add
  Sub
  Mul
  Less
  Equal
}

///|
pub(all) enum Division {
  Quotient
  Remainder
}

///|
pub(all) enum DivisorGuard {
  ZeroPattern
  NamedCondition
  TupleBinding
  TupleSubject
  PredicateAlias
  InductorAlias
  GuardedArm
}

///|
pub(all) enum Expr {
  Num(@bigint.BigInt)
  Flag(Bool)
  Var(Int32)
  Binary(Op, Expr, Expr)
  DivOr(DivisorGuard, Division, Expr, Expr, Expr)
  Branch(Expr, Expr, Expr)
  Let(Int32, Expr, Expr)
  Lambda(Int32, Ty, Expr)
  Call(Expr, Expr)
}

///|
pub struct Program {
  body : Expr
  result : Ty
}

///|
fn Expr::infer(self : Expr, scope : Map[Int32, Ty]) -> Ty? {
  match self {
    Num(_) => Some(Int)
    Flag(_) => Some(Bool)
    Var(id) => scope.get(id)
    Binary(op, lhs, rhs) => {
      guard lhs.infer(scope) == Some(Int) && rhs.infer(scope) == Some(Int) else {
        return None
      }
      match op {
        Add | Sub | Mul => Some(Int)
        Less | Equal => Some(Bool)
      }
    }
    DivOr(_, _, numerator, divisor, fallback) => {
      guard numerator.infer(scope) == Some(Int) &&
        divisor.infer(scope) == Some(Int) &&
        fallback.infer(scope) == Some(Int) else {
        return None
      }
      Some(Int)
    }
    Branch(condition, yes, no) => {
      guard condition.infer(scope) == Some(Bool) else { return None }
      let ty = yes.infer(scope)
      if ty == no.infer(scope) {
        ty
      } else {
        None
      }
    }
    Let(id, value, body) => {
      guard id >= 0 && value.infer(scope) is Some(ty) else { return None }
      let inner = scope.copy()
      inner[id] = ty
      body.infer(inner)
    }
    Lambda(id, param, body) => {
      guard id >= 0 else { return None }
      let inner = scope.copy()
      inner[id] = param
      body.infer(inner).map(result => Arrow(param, result))
    }
    Call(callee, arg) => {
      guard callee.infer(scope) is Some(Arrow(param, result)) else {
        return None
      }
      if arg.infer(scope) == Some(param) {
        Some(result)
      } else {
        None
      }
    }
  }
}

///|
pub fn Expr::check(self : Expr) -> Program? {
  match self.infer({}) {
    Some(Arrow(_, _)) | None => None
    Some(result) => Some({ body: self, result, })
  }
}

///|
fn Ty::source(self : Ty) -> String {
  match self {
    Int => "Int"
    Bool => "Bool"
    Arrow(input, output) => "(\{input.source()} -> \{output.source()})"
  }
}

///|
fn Op::source(self : Op) -> String {
  match self {
    Add => "+"
    Sub => "-"
    Mul => "*"
    Less => "<"
    Equal => "=="
  }
}

///|
fn Expr::source(self : Expr) -> String {
  match self {
    Num(n) => if n < 0N { "(\{n})" } else { n.to_string() }
    Flag(b) => b.to_string()
    Var(id) => "x\{id}"
    Binary(op, lhs, rhs) => "(\{lhs.source()} \{op.source()} \{rhs.source()})"
    DivOr(form, op, numerator, divisor, fallback) => {
      let sign = match op {
        Quotient => "/"
        Remainder => "%"
      }
      let n = numerator.source()
      let zero = fallback.source()
      let body = match form {
        ZeroPattern => "if 0 = d { \{zero} } else { \{n} \{sign} d }"
        NamedCondition =>
          "if h: Int.is_nonzero(d) { \{n} \{sign} d } else { \{zero} }"
        TupleBinding =>
          "if (let v = d, Int.is_nonzero(v)) { \{n} \{sign} v } else { \{zero} }"
        // The last subject reads the outer v; only the result reads d as v.
        TupleSubject =>
          "{ let v = 0; if (let v = d, Int.is_nonzero(d), 0 = v) { \{n} \{sign} v } else { \{zero} } }"
        PredicateAlias =>
          "{ let ok = Int.is_nonzero(d); if ok { \{n} \{sign} d } else { \{zero} } }"
        // Folding addition over [d] gives a function sending zero to d.
        InductorAlias =>
          "{ let fold = List.inductor[Int]; let v = fold(_ => (Int -> Int), x => x, (a, _, ih) => x => ih(x + a), [d])(0); if Int.is_nonzero(v) { \{n} \{sign} v } else { \{zero} } }"
        GuardedArm =>
          "match d { let v when Int.is_nonzero(v) => \{n} \{sign} v, _ => \{zero} }"
      }
      // Check the proof against a neutral parameter, even for a closed zero argument.
      "((d: Int) => (\{body}))(\{divisor.source()})"
    }
    Branch(condition, yes, no) =>
      "(if (\{condition.source()}) { \{yes.source()} } else { \{no.source()} })"
    Let(id, value, body) =>
      "{ let x\{id} = \{value.source()}; \{body.source()} }"
    Lambda(id, ty, body) => "((x\{id}: \{ty.source()}) => \{body.source()})"
    Call(callee, arg) => "\{callee.source()}(\{arg.source()})"
  }
}

///|
pub fn Program::emit(self : Program) -> String {
  "fn main() -> \{self.result.source()} { \{self.body.source()} }\n"
}
