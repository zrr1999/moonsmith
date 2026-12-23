///|
test "closures capture outer names, including across type-changing shadowing" {
  let body : Expr = Let(
    0,
    Num(50N),
    Let(
      1,
      Lambda(2, Int, Binary(Sub, Var(0), Var(2))),
      Let(0, Flag(true), Branch(Var(0), Call(Var(1), Num(8N)), Num(0N))),
    ),
  )
  let p = body.check().unwrap()
  @debug.assert_eq(p.result, Int)
  @debug.assert_eq(
    p.emit(),
    "fn main() -> Int { { let x0 = 50; { let x1 = ((x2: Int) => (x0 - x2)); { let x0 = true; (if x0 { x1(8) } else { 0 }) } } } }\n",
  )
  let higher : Expr = Call(
    Lambda(0, Arrow(Int, Bool), Call(Var(0), Num(-18446744073709551617N))),
    Lambda(1, Int, Binary(Less, Var(1), Num(0N))),
  )
  @debug.assert_eq(higher.check().unwrap().result, Bool)
}

///|
test "free names, leaked bindings, recursion and ill-typed applications are not programs" {
  for
    expr in [
      Expr::Var(0),
      Let(0, Var(0), Var(0)),
      Let(-1, Num(1N), Var(-1)),
      Lambda(0, Int, Var(0)),
      Binary(Add, Let(0, Num(1N), Var(0)), Var(0)),
      Binary(Mul, Flag(true), Num(1N)),
      Branch(Num(1N), Num(2N), Num(3N)),
      Branch(Flag(false), Num(2N), Flag(false)),
      Call(Num(0N), Num(1N)),
      Call(Lambda(0, Bool, Var(0)), Num(0N)),
    ] {
    assert_true(expr.check() is None)
  }
}

///|
test "scalar lines are canonical, unbounded and tied to the declared type" {
  let int = parse_protocol("spore-int-line-v1").unwrap()
  for
    line in [
      "0\n", "-18446744073709551617\n", "123456789012345678901234567890\n",
    ] {
    @debug.assert_eq(int.normalize_output(line), Some(line))
    @debug.assert_eq(Ty::Bool.normalize_output(line), None)
  }
  for
    line in [
      "", "\n", "-\n", "01\n", "-0\n", "+1\n", "3", "1\r\n", "1\n2\n", " 3\n", "９\n",
      "true\n",
    ] {
    @debug.assert_eq(int.normalize_output(line), None)
  }
  @debug.assert_eq(parse_protocol("moonbit-int32-line-v1"), None)
  @debug.assert_eq(Ty::Bool.normalize_output("false\n"), Some("false\n"))
}
