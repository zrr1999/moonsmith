fn exact(n: Int, d: Int) -> Int {
  let x = n;
  if (let x = d, Int.is_nonzero(x), n % x == 0) { n / x } else { x }
}

fn main() -> Int { 100 * exact(-42, -7) + 10 * exact(5, 3) + exact(7, 0) }
