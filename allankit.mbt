///|
/// Input units. Phase samples are time errors in seconds, never radians.
#derive(Eq)
pub(all) enum Input {
  Frequency
  Phase
}

///|
/// Raised for invalid configuration, invalid input, or numerical overflow.
#derive(Eq)
pub(all) suberror AnalysisError {
  InvalidInterval
  MissingFactors
  InvalidFactor(Int32)
  RepeatedFactor(Int32)
  InvalidSample
  NumericLimit
}

///|
/// A deviation with its actual number of quadratic terms. Overlapping
/// terms need not be statistically independent.
#derive(Eq, @json.ToJson)
pub struct Estimate {
  value : Double
  terms : Int32
}

///|
/// Estimates at a single averaging factor. Missing estimates mean that
/// no contiguous segment is long enough. Only tau and TDEV are in seconds.
#derive(Eq, @json.ToJson)
pub struct Point {
  m : Int32
  tau : Double
  adev : Estimate?
  oadev : Estimate?
  mdev : Estimate?
  tdev : Estimate?
  hdev : Estimate?
  ohdev : Estimate?
}

///|
/// History for just one contiguous run, with no energy totals.
priv struct History {
  raw : Delay
  delta : Rolling
  previous : Delay
  smoothing : Rolling
  mut offset : Int32
}

///|
fn History::new(m : Int32) -> History {
  {
    raw: Delay::new(m),
    delta: Rolling::new(m),
    previous: Delay::new(m),
    smoothing: Rolling::new(m),
    offset: 0,
  }
}

///|
priv struct Band {
  m : Int32
  tau : Double
  mut history : History
  allan : Energy
  overlapping : Energy
  modified : Energy
  hadamard : Energy
  hadamard_overlap : Energy
}

///|
fn Band::new(m : Int32, tau : Double) -> Band {
  {
    m,
    tau,
    history: History::new(m),
    allan: Energy::new(),
    overlapping: Energy::new(),
    modified: Energy::new(),
    hadamard: Energy::new(),
    hadamard_overlap: Energy::new(),
  }
}

///|
/// The mean of m lagged differences equals the difference of adjacent
/// m-sample means. Subtract first to reject a large common frequency offset.
fn Band::step(self : Band, y : Double) -> Unit raise AnalysisError {
  let h = self.history
  guard h.raw.feed(y) is Some(older) else { return }
  let dy = y - older
  guard dy.is_finite() else { raise NumericLimit }
  guard h.delta.feed(dy) is Some(d) else { return }
  self.overlapping.add(d)
  if h.offset == 0 {
    self.allan.add(d)
  }
  if h.previous.feed(d) is Some(prior) {
    self.hadamard_overlap.add(d - prior)
    if h.offset == 0 {
      self.hadamard.add(d - prior)
    }
  }
  if h.smoothing.feed(d) is Some(smooth) {
    self.modified.add(smooth)
  }
  h.offset = (h.offset + 1) % self.m
}

///|
fn Band::point(self : Band) -> Point raise AnalysisError {
  let mdev = self.modified.estimate(2.0)
  let tdev = match mdev {
    None => None
    Some(e) => {
      let value = e.value * (self.tau / 3.0.sqrt())
      guard value.is_finite() else { raise NumericLimit }
      Some(Estimate::{ value, terms: e.terms, })
    }
  }
  {
    m: self.m,
    tau: self.tau,
    adev: self.allan.estimate(2.0),
    oadev: self.overlapping.estimate(2.0),
    mdev,
    tdev,
    hdev: self.hadamard.estimate(6.0),
    ohdev: self.hadamard_overlap.estimate(6.0),
  }
}

///|
/// A multi-scale accumulator for a uniformly sampled clock record.
pub struct Stream {
  priv dt : Double
  priv input : Input
  priv bands : Array[Band]
  priv mut last_phase : Double?
  priv mut failed : Bool
}

///|
/// Start a record. dt is the interval in seconds, factors are distinct
/// positive integer multiples of dt, returned in caller order.
pub fn Stream::new(
  dt~ : Double,
  factors~ : Array[Int32],
  input~ : Input = Frequency,
) -> Stream raise AnalysisError {
  guard dt.is_finite() && dt > 0.0 else { raise InvalidInterval }
  guard !factors.is_empty() else { raise MissingFactors }
  let seen : Map[Int32, Bool] = Map([])
  let bands = []
  for m in factors {
    let tau = dt * m.to_double()
    guard m > 0 && tau.is_finite() else { raise InvalidFactor(m) }
    guard !seen.contains(m) else { raise RepeatedFactor(m) }
    seen[m] = true
    bands.push(Band::new(m, tau))
  }
  { dt, input, bands, last_phase: None, failed: false, }
}

///|
/// Append one observation. Non-finite observations are rejected without
/// consuming them. A numeric overflow invalidates the stream.
pub fn Stream::push(self : Stream, x : Double) -> Unit raise AnalysisError {
  guard !self.failed else { raise NumericLimit }
  guard x.is_finite() else { raise InvalidSample }
  let y = match self.input {
    Frequency => x
    Phase => {
      let previous = self.last_phase
      self.last_phase = Some(x)
      guard previous is Some(p) else { return }
      let next = (x - p) / self.dt
      if x != p && next == 0.0 {
        self.failed = true
        raise NumericLimit
      }
      next
    }
  }
  // A partial update on overflow must never be reported as a valid result.
  self.failed = true
  guard y.is_finite() else { raise NumericLimit }
  for band in self.bands {
    band.step(y)
  }
  self.failed = false
}

///|
/// Feed another chunk of the same run. No implicit gap between chunks.
pub fn Stream::push_many(
  self : Stream,
  data : Array[Double],
) -> Unit raise AnalysisError {
  for x in data {
    self.push(x)
  }
}

///|
/// End a run. Keep pooled sums and counts, discard all window history.
/// The next phase observation establishes a new baseline.
pub fn Stream::gap(self : Stream) -> Unit {
  self.last_phase = None
  for band in self.bands {
    band.history = History::new(band.m)
  }
}

///|
/// Read a snapshot without changing the stream.
pub fn Stream::snapshot(self : Stream) -> Array[Point] raise AnalysisError {
  guard !self.failed else { raise NumericLimit }
  self.bands.map(b => b.point())
}

///|
/// Analyze a single continuous record. For missing data, use Stream::gap.
pub fn analyze(
  data : Array[Double],
  dt~ : Double,
  factors~ : Array[Int32],
  input~ : Input = Frequency,
) -> Array[Point] raise AnalysisError {
  let stream = Stream::new(dt~, factors~, input~)
  stream.push_many(data)
  stream.snapshot()
}
