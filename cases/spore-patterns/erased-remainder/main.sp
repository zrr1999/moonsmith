fn residue(d: Int, erased proof: when (Int.is_nonzero(d))) -> Int {
  (-18446744073709551617) % d
}

fn digit(d: Int) -> Int {
  if h: Int.is_nonzero(d) { residue(d, h) } else { 8 }
}

fn main() -> Int { 10 * digit(-7) + digit(0) }
