///|
/// A tick count is deliberately never decoded as a JSON number. JS loses
/// consecutive integer ticks above 2^53. Reject signs, spaces and exponents.
fn tick(s : String) -> Int64? {
  guard !s.is_empty() else { return None }
  for ch in s {
    guard ch >= '0' && ch <= '9' else { return None }
  }
  let value = @string.parse_int64(s[:], radix=10) catch { _ => return None }
  Some(value)
}

///|
fn run_timed(
  req : Request,
  input : @allankit.Input,
  times : Array[Json],
  stride : String,
) -> Json raise {
  guard times.length() == req.samples.length() && !times.is_empty() else {
    return { "error": "expected matching non-empty timestamps and samples" }
  }
  guard tick(stride) is Some(step) && step > 0L else {
    return { "error": "step must be a positive Int64 string" }
  }
  let stream = @allankit.TimedStream::new(
    dt=req.dt,
    factors=req.factors,
    input~,
    step~,
  )
  let gaps : Array[Json] = []
  let mut total = 0L
  let mut previous = 0L
  let mut length = 0
  let mut longest = 0
  for i, time in times {
    let row = i + 1
    guard time is String(s) && tick(s) is Some(t) else {
      return { "row": row, "error": "invalid timestamp" }
    }
    guard req.samples[i] is Number(value, ..) else {
      return { "row": row, "error": "invalid sample" }
    }
    let missing = stream.push(t, value) catch {
      error => return { "row": row, "error": Show::to_string(error) }
    }
    if missing > 0L {
      gaps.push({
        "row": row,
        "previous": previous.to_string(),
        "current": t.to_string(),
        "missing": missing.to_string(),
      })
      // The monotone time range bounds the total by Int64::max_value.
      total += missing
      length = 0
    }
    length += 1
    longest = Int32::max(longest, length)
    previous = t
  }
  {
    "rows": Json::array(stream.snapshot().map(point_json)),
    "segments": gaps.length() + 1,
    "longest": longest,
    "missing": total.to_string(),
    "gaps": Json::array(gaps),
  }
}
