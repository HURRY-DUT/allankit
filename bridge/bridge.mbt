///|
#derive(@json.FromJson)
priv struct Request {
  kind : String
  dt : Double
  factors : Array[Int32]
  samples : Array[Json]
}

///|
fn run(req : Request) -> Array[@allankit.Point] raise {
  let input : @allankit.Input = match req.kind {
    "phase" => Phase
    "frequency" => Frequency
    _ => fail("Expected frequency or phase")
  }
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
/// JSON boundary for the standalone demo. A null is an explicit gap.
#export_name("runAllan")
pub fn calculate(text : String) -> String {
  let rows = try {
    let req : Request = @json.from_json(@json.parse(text[:]))
    run(req)
  } catch {
    e => {
      let result : Json = { "error": e.to_string() }
      return result.stringify()
    }
  }
  let result : Json = { "rows": Json::array(rows.map(point_json)) }
  result.stringify()
}
