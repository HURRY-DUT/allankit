///|
/// A growing delay line. A large requested factor costs only as much as
/// the data received so far. The cursor returns to zero every width inputs.
priv struct Delay {
  width : Int32
  data : Array[Double]
  mut cursor : Int32
}

///|
fn Delay::new(width : Int32) -> Delay {
  { width, data: [], cursor: 0, }
}

///|
fn Delay::feed(self : Delay, v : Double) -> Double? {
  if self.data.length() < self.width {
    self.data.push(v)
    return None
  }
  let old = self.data[self.cursor]
  self.data[self.cursor] = v
  self.cursor = (self.cursor + 1) % self.width
  Some(old)
}

///|
/// Neumaier compensation retains small differences when signs alternate.
priv struct Sum {
  mut hi : Double
  mut lo : Double
}

///|
fn Sum::new() -> Sum {
  { hi: 0.0, lo: 0.0, }
}

///|
fn Sum::add(self : Sum, v : Double) -> Unit {
  let s = self.hi + v
  if self.hi.abs() >= v.abs() {
    self.lo += self.hi - s + v
  } else {
    self.lo += v - s + self.hi
  }
  self.hi = s
}

///|
/// Maintain a second, independent block sum. At a block boundary it is
/// exactly the active window, so sliding roundoff never accumulates forever.
priv struct Rolling {
  values : Delay
  running : Sum
  block : Sum
}

///|
fn Rolling::new(width : Int32) -> Rolling {
  { values: Delay::new(width), running: Sum::new(), block: Sum::new(), }
}

///|
fn Rolling::feed(self : Rolling, v : Double) -> Double? {
  let q = self.values
  if q.feed(v) is Some(old) {
    self.running.add(-old)
  }
  self.block.add(v)
  self.running.add(v)
  if q.data.length() < q.width {
    return None
  }
  if q.cursor == 0 {
    self.running.hi = self.block.hi
    self.running.lo = self.block.lo
    self.block.hi = 0.0
    self.block.lo = 0.0
  }
  Some((self.running.hi + self.running.lo) / q.width.to_double())
}

///|
/// Scaled sum of squares. Do not square a tiny fractional frequency
/// directly: even when its square underflows, the deviation can be finite.
priv struct Energy {
  mut scale : Double
  mut squares : Double
  mut terms : Int32
}

///|
fn Energy::new() -> Energy {
  { scale: 0.0, squares: 0.0, terms: 0, }
}

///|
fn Energy::add(self : Energy, diff : Double) -> Unit raise AnalysisError {
  guard diff.is_finite() && self.terms < 2147483647 else { raise NumericLimit }
  self.terms += 1
  let x = diff.abs()
  if x > self.scale {
    let r = self.scale / x
    self.squares = 1.0 + self.squares * r * r
    self.scale = x
  } else if x > 0.0 {
    let r = x / self.scale
    self.squares += r * r
  }
}

///|
fn Energy::estimate(self : Energy, divisor : Double) -> Estimate? {
  if self.terms == 0 {
    None
  } else {
    let value = self.scale *
      (self.squares / self.terms.to_double() / divisor).sqrt()
    Some({ value, terms: self.terms, })
  }
}
