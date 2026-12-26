type Digits {
  cases {
    case End;
    case More { pub field digit: Int; pub field tail: Digits; }
  }
}

fn fold(xs: Digits, acc: Int) -> Int {
  match xs {
    Digits.End {} => acc,
    Digits.More { digit: let n, tail: let rest } => fold(rest, acc * 10 + n)
  }
}

fn main() -> Int {
  let last = Digits.More { digit: 8, tail: Digits.End {} };
  fold(Digits.More { digit: 3, tail: last }, 0)
}
