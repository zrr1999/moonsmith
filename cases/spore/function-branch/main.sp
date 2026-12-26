fn main() -> Bool {
  let n = 12;
  let f = if (n == 12) { (x: Int) => n - x } else { (x: Int) => x - n };
  f(9) < 0
}
