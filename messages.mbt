///|
/// User-facing diagnostics for configuration and numerical errors.
pub impl Show for AnalysisError with fn output(self, logger) {
  let msg = match self {
    InvalidInterval => "dt must be finite and positive"
    MissingFactors => "at least one averaging factor is required"
    InvalidFactor(m) => "invalid factor or overflowing averaging time: \{m}"
    RepeatedFactor(m) => "duplicate averaging factor: \{m}"
    InvalidSample => "non-finite sample: use gap() for missing data"
    NumericLimit =>
      "numeric range exceeded: rescale the data or shorten the record"
  }
  logger.write_string(msg)
}
