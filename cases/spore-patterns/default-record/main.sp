type Gate {
  pub field code: Int;
  match Gate { code: 0 };
}

fn read(gate: Gate, d: Int) -> Int {
  if gate { if 0 = d { 8 } else { (-17) % d } } else { gate.code }
}

fn main() -> Int {
  let open = Gate { code: 0 };
  100 * read(open, -5) + 10 * read(open, 0) + read(Gate { code: 5 }, 0)
}
