fn exact(n: Int, d: Int) -> Bool {
  if (Int.is_nonzero(d), n % d == 0) { true } else { false }
}
