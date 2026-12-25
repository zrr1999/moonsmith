///|
test "literal cost counts magnitude bits without narrowing positive or negative integers" {
  for value in [18446744073709551616N, -18446744073709551616N] {
    let p = Expr::Num(value).check().unwrap()
    @debug.assert_eq(p.cost().integer_magnitude, 65L)
    let smaller = p.candidates()
    @debug.assert_eq(smaller.map(c => c.cost().integer_magnitude), [0L, 64L])
    assert_true(smaller[1].body is Num(half) && half == value / 2N)
    assert_true(smaller[0].candidates().is_empty())
  }
}

///|
test "reducing a divisor to zero retains its guard and fallback" {
  let program = Expr::DivOr(GuardedArm, Quotient, Num(-29N), Num(-6N), Num(1N))
    .check()
    .unwrap()
  @debug.assert_eq(program.cost().integer_magnitude, 9L)
  let options = program.candidates()
  assert_true(options.any(p => p.body is Num(n) && n == 1N))
  assert_true(
    options.any(p => {
      p.body is DivOr(GuardedArm, Quotient, Num(n), Num(d), Num(z)) &&
      n == -29N &&
      d == 0N &&
      z == 1N
    }),
  )
  for candidate in options {
    assert_true(candidate.smaller(program))
    @debug.assert_eq(candidate.result, Int)
  }
}

///|
test "simplification preserves closure, result type and lexical scope" {
  let inner : Expr = Let(0, Num(2N), Binary(Add, Var(0), Num(3N)))
  let program = Expr::Let(0, Num(1N), inner).check().unwrap()
  let options = program.candidates()
  assert_true(options.any(p => p.emit() == inner.check().unwrap().emit()))
  assert_false(
    options.any(p => p.body is Let(0, Num(1N), Binary(Add, Var(0), _))),
  )
  let call = Expr::Call(Lambda(1, Int, Flag(true)), Num(4N)).check().unwrap()
  assert_true(call.candidates().any(p => p.body is Flag(true)))
  let branch = Expr::Branch(Flag(true), Num(42N), Num(7N)).check().unwrap()
  assert_true(branch.candidates().any(p => p.body is Num(42N)))
  for generator in [Generator::ScalarV1, GuardsV1, GuardsV2] {
    for seed = 0; seed < 24; seed = seed + 1 {
      let (initial, _) = synthesize(seed, max_nodes=32, generator~)
      let seen : Map[String, Unit] = Map([])
      for candidate in initial.candidates() {
        assert_true(
          candidate.body.check() is Some(p) && p.result == initial.result,
        )
        assert_true(candidate.smaller(initial))
        assert_false(seen.contains(candidate.emit()))
        seen[candidate.emit()] = ()
      }
    }
  }
}
