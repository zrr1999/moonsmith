fn choose(d: Int, z: when (Int.is_nonzero(d)), a: when (Int.is_nonzero(d))) -> Int.NonZero { d }
fn second(d: Int, z: when (Int.is_nonzero(d)), a: when (Int.is_nonzero(d))) -> (choose(d, z, a).valid ~= a) {
  refl(a)
}
