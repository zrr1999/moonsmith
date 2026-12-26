fn main() -> Int {
  let x = 50;
  let subtract = (n: Int) => x - n;
  { let x = 8; subtract(x) }
}
