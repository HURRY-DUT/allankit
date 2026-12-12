///|
/// Errors for a fixed grid of integer timestamps. A rejected timestamp does
/// not change the time origin or end the current run.
#derive(Eq)
pub(all) suberror TimingError {
  InvalidStep
  NegativeTimestamp
  DuplicateTimestamp
  ReversedTimestamp
  OffGrid
  AnalysisFailure(AnalysisError)
}

///|
pub impl Show for TimingError with fn output(self, logger) {
  let message = match self {
    InvalidStep => "step must be a positive integer"
    NegativeTimestamp => "invalid timestamp"
    DuplicateTimestamp => "duplicate timestamp"
    ReversedTimestamp => "timestamps out of order"
    OffGrid => "interval is not a multiple of step"
    AnalysisFailure(InvalidSample) => "invalid sample"
    AnalysisFailure(e) => Show::to_string(e)
  }
  logger.write_string(message)
}

///|
/// Consume fixed-cadence readings with an exact tick counter.
/// Only the last accepted timestamp is retained in addition to the stream.
pub struct TimedStream {
  priv core : Stream
  priv step : Int64
  priv mut last : Int64?
}

///|
/// One sample interval is step ticks and lasts dt seconds. The first
/// timestamp sets the grid origin; it need not be a multiple of step.
pub fn TimedStream::new(
  dt~ : Double,
  step~ : Int64,
  factors~ : Array[Int32],
  input~ : Input = Frequency,
) -> TimedStream raise TimingError {
  guard step > 0L else { raise InvalidStep }
  let core = Stream::new(dt~, factors~, input~) catch {
    e => raise AnalysisFailure(e)
  }
  { core, step, last: None, }
}

///|
/// Return the exact number of missing ticks in units of one sample interval.
/// Never allocate or interpolate the missing samples, even for very long gaps.
pub fn TimedStream::push(
  self : TimedStream,
  timestamp : Int64,
  sample : Double,
) -> Int64 raise TimingError {
  guard timestamp >= 0L else { raise NegativeTimestamp }
  guard sample.is_finite() else { raise AnalysisFailure(InvalidSample) }
  let missing = match self.last {
    None => 0L
    Some(t) => {
      guard timestamp != t else { raise DuplicateTimestamp }
      guard timestamp > t else { raise ReversedTimestamp }
      // Both are non-negative. Subtraction fits even at the Int64 limit.
      let delta = timestamp - t
      guard delta % self.step == 0L else { raise OffGrid }
      delta / self.step - 1L
    }
  }
  if missing > 0L {
    self.core.gap()
  }
  self.core.push(sample) catch {
    e => raise AnalysisFailure(e)
  }
  self.last = Some(timestamp)
  missing
}

///|
/// Compute the pooled estimates for all accepted runs without consuming data.
pub fn TimedStream::snapshot(
  self : TimedStream,
) -> Array[Point] raise AnalysisError {
  self.core.snapshot()
}
