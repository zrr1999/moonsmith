fn main() -> Int {
  let n = 18446744073709551617;
  let f = (x: Int) => n - x;
  f(5) - f(12)
}
