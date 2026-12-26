fn mark(log: Ref[Int], digit: Int) ~> Bool {
  Ref.set(log, Ref.get(log) * 10 + digit);
  digit == 2
}

fn main() ~> Int {
  let log = Ref.new(0);
  match (mark(log, 1), mark(log, 2)) {
    (Bool.True {}, _) => 0,
    (_, Bool.True {}) when (false, mark(log, 3)) => 0,
    _ => Ref.get(log),
  }
}
