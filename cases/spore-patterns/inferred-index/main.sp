type Pick[left: Bool] { pub field a: Int; pub field b: Int; }

fn choose[left: Bool](p: Pick[left]) -> Int {
  if left { p.a } else { p.b }
}

fn reader(flag: Bool) -> (() -> Int) {
  let pair = Pick[flag] { a: 4, b: 9 };
  () => choose(pair)
}

fn main() -> Int { 10 * reader(false)() + reader(true)() }
