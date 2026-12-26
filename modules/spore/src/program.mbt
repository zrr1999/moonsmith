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
pub(all) enum Expr {
  Num(@bigint.BigInt)
  Flag(Bool)
  Var(Int32)
  Binary(Op, Expr, Expr)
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
