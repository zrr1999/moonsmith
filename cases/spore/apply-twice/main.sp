fn twice(f: Int -> Int, x: Int) -> Int { f(f(x)) }

fn main() -> Int { twice((n: Int) => n * 3 + 1, 2) }
