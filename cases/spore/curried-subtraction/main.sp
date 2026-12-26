fn offset(left: Int) -> (Int -> Int) {
  right => left - right
}

fn main() -> Int { offset(7)(23) }
