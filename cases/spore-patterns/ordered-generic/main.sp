type Lane[A: Type] {
  cases {
    case Closed;
    case Open { pub field value: A; }
  }
}

fn digit(lane: Lane[Int]) -> Int {
  match lane {
    Lane[Int].Open { value: 0 } => 6,
    Lane[Int].Open { value: let n } when n < 0 => 0 - n,
    Lane[Int].Open { value: let n } => n + 1,
    Lane[Int].Closed {} => 0
  }
}

fn main() -> Int {
  100 * digit(Lane[Int].Open { value: 0 }) +
  10 * digit(Lane[Int].Open { value: -2 }) +
  digit(Lane[Int].Open { value: 3 }) + digit(Lane[Int].Closed {})
}
