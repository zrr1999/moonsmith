fn main() -> Bool {
  let less = (x: Int) => x < (-9223372036854775808);
  less(-9223372036854775809)
}
