///|
test "generation is repeatable, type checked and bounded even at the smallest budget" {
  for max_nodes in [1, 2, 3, 4, 15, 16, 48, 96] {
    for seed = -64; seed < 64; seed = seed + 1 {
      let (program, record) = synthesize(seed, max_nodes~)
      let (again, replay) = synthesize(seed, max_nodes~)
      @debug.assert_eq(again.emit(), program.emit())
      @debug.assert_eq(record, replay)
      @debug.assert_eq(record.generator, "spore-scalar-v1")
      @debug.assert_eq(record.seed, seed)
      @debug.assert_eq(record.max_nodes, max_nodes)
      assert_true(record.nodes >= 1 && record.nodes <= max_nodes)
      assert_true(record.depth >= 0 && record.depth < record.nodes)
      if max_nodes == 1 {
        assert_true(program.body is Num(_))
      }
      assert_true(program.result.protocol() is Some(_))
    }
  }
  for max_nodes in [-1, 0, 97] {
    let generated = Some(synthesize(0, max_nodes~)) catch { _ => None }
    assert_true(generated is None)
  }
}

///|
test "fixed streams exercise higher order calls, captured shadowing and wide integers" {
  let mut higher = false
  let mut shadowed = false
  let mut wide = false
  let mut boolean = false
  let sources : Map[String, Unit] = Map([])
  for seed = 0; seed < 128; seed = seed + 1 {
    let (program, _) = synthesize(seed, max_nodes=48)
    sources[program.emit()] = ()
    if program.result == Bool {
      boolean = true
    }
    if program.body is Let(_, Num(n), body) {
      if n.bit_length() > 64 {
        wide = true
      }
      match body {
        Call(Lambda(_, Arrow(_, _), _), Lambda(_, _, _)) => higher = true
        Let(_, Lambda(_, _, _), Let(0, _, _)) => shadowed = true
        _ => ()
      }
    }
  }
  assert_true(higher && shadowed && wide && boolean)
  @debug.assert_eq(sources.length(), 128)
}

///|
test "strict guards check a saved divisor without depending on sibling bindings" {
  let mut tuple = false
  let mut aliased = false
  let mut fold = false
  fn inspect(expr : Expr) -> Unit {
    if expr is DivOr(form, _, n, _, _) {
      match form {
        TupleSubject => tuple = true
        PredicateAlias => aliased = true
        InductorAlias => fold = true
        TupleBinding => abort("a strict tuple cannot bind the next subject")
        _ => ()
      }
      inspect(n)
    }
  }
  for seed = -32; seed < 32; seed = seed + 1 {
    let (program, record) = synthesize(seed, max_nodes=48, generator=GuardsV2)
    inspect(program.body)
    let (again, _) = synthesize(
      seed,
      max_nodes=48,
      generator=parse_generator(record.generator),
    )
    @debug.assert_eq(again.emit(), program.emit())
  }
  assert_true(tuple && aliased && fold)
}

///|
test "guarded seeds reproduce nested integer division within the recorded budget" {
  let mut nested = false
  for max_nodes in [4, 5, 6, 7, 8, 48, 96] {
    for seed = -32; seed < 32; seed = seed + 1 {
      let (program, record) = synthesize(seed, max_nodes~, generator=GuardsV1)
      @debug.assert_eq(record.generator, "spore-guards-v1")
      @debug.assert_eq(program.result, Int)
      assert_true(program.body is DivOr(_, _, _, _, _))
      assert_true(record.nodes >= 4 && record.nodes <= max_nodes)
      if max_nodes == 4 {
        @debug.assert_eq(record.depth, 1)
      }
      if program.body is DivOr(_, _, DivOr(_, _, _, _, _), _, _) {
        nested = true
      }
      let (again, saved) = synthesize(
        record.seed,
        max_nodes=record.max_nodes,
        generator=parse_generator(record.generator),
      )
      @debug.assert_eq(saved, record)
      @debug.assert_eq(again.emit(), program.emit())
    }
  }
  assert_true(nested)
}
