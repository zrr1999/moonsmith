fn exact(n: Int, d: Int) -> Int {
  let x = n;
  if (let x = d, x == n, Int.is_nonzero(d)) {
    if n % x == 0 { n / x } else { n }
  } else { x }
}

fn main() -> Int { 100 * exact(-42, -7) + 10 * exact(5, 3) + exact(7, 0) }
