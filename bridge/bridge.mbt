///|
#derive(@json.FromJson)
priv struct Request {
  kind : String
  dt : Double
  factors : Array[Int32]
  samples : Array[Json]
}

///|
fn run(req : Request, input : @allankit.Input) -> Array[@allankit.Point] raise {
  let stream = @allankit.Stream::new(dt=req.dt, factors=req.factors, input~)
  for sample in req.samples {
    match sample {
      Null => stream.gap()
      Number(v, ..) => stream.push(v)
      _ => fail("Use numbers or null for the sample series")
    }
  }
  stream.snapshot()
}

///|
/// Keep keys for missing results so the browser can distinguish null from zero.
fn point_json(p : @allankit.Point) -> Json {
  fn estimate(e : @allankit.Estimate?) -> Json {
    match e {
      None => @json.null
      Some(value) => @json.to_json(value)
    }
  }
  {
    "m": p.m,
    "tau": p.tau,
    "adev": estimate(p.adev),
    "oadev": estimate(p.oadev),
    "mdev": estimate(p.mdev),
    "tdev": estimate(p.tdev),
    "hdev": estimate(p.hdev),
    "ohdev": estimate(p.ohdev),
  }
}

///|
/// The original null-delimited format and the timestamped format are
/// mutually exclusive. Do not silently discard one field of a timed request.
#export_name("runAllan")
pub fn calculate(text : String) -> String {
  let rows = try {
    let raw = @json.parse(text[:])
    let req : Request = @json.from_json(raw)
    let input : @allankit.Input = match req.kind {
      "phase" => Phase
      "frequency" => Frequency
      _ => fail("Expected frequency or phase")
    }
    guard raw is Object(obj) else { fail("Expected a JSON object") }
    match (obj.get("timestamps"), obj.get("step")) {
      (None, None) => run(req, input)
      (Some(Array(times)), Some(String(step))) =>
        return run_timed(req, input, times, step).stringify()
      _ => fail("Expected timestamps array and step string together")
    }
  } catch {
    e => {
      let result : Json = { "error": e.to_string() }
      return result.stringify()
    }
  }
  let result : Json = { "rows": Json::array(rows.map(point_json)) }
  result.stringify()
}
