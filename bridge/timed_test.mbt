///|
test "gap report and exact tick counts at large offsets" {
  let result = @bridge.calculate(
    (
      #|{"kind":"frequency","dt":1,"factors":[1],"samples":[0,2,100,101,102],"timestamps":["9007199254740992","9007199254740993","9007199254740996","9007199254740997","9007199254740998"],"step":"1"}
    ),
  )
  assert_true(
    @json.parse(result[:])
    is {
      "rows": [{ "oadev": { "value": 1, "terms": 3, .. }, .. }],
      "segments": 2,
      "longest": 3,
      "missing": "2",
      "gaps": [
        {
          "row": 3,
          "previous": "9007199254740993",
          "current": "9007199254740996",
          "missing": "2",
          ..
        },
      ],
      ..
    },
  )
}

///|
test "validate every timestamp and report the first bad row without estimates" {
  for
    (bad, message) in [
      ("1", "duplicate timestamp"),
      ("0", "timestamps out of order"),
      ("2", "interval is not a multiple of step"),
      ("9223372036854775808", "invalid timestamp"),
      ("-1", "invalid timestamp"),
      ("+3", "invalid timestamp"),
      ("3e0", "invalid timestamp"),
      ("", "invalid timestamp"),
      (" 3", "invalid timestamp"),
    ] {
    let result = @bridge.calculate(
      "{\"kind\":\"phase\",\"dt\":1,\"factors\":[1],\"samples\":[0,1],\"timestamps\":[\"1\",\"\{bad}\"],\"step\":\"2\"}",
    )
    let obj = @json.parse(result[:])
    assert_true(obj is { "error": String(msg), "row": 2, .. } && msg == message)
    assert_true(obj is Object(fields) && !fields.contains("rows"))
  }
}

///|
test "partial and mixed input modes are not accepted" {
  for
    tail in [
      "\"timestamps\":[\"1\",\"2\"]", "\"step\":\"1\"", "\"timestamps\":[\"1\"],\"step\":\"1\"",
      "\"timestamps\":[1,2],\"step\":\"1\"", "\"timestamps\":[\"1\",\"2\"],\"step\":\"0\"",
      "\"timestamps\":null,\"step\":null", "\"timestamps\":[\"1\",\"2\"],\"step\":1",
    ] {
    let result = @bridge.calculate(
      "{\"kind\":\"phase\",\"dt\":1,\"factors\":[1],\"samples\":[0,1],\{tail}}",
    )
    assert_true(@json.parse(result[:]) is { "error": String(_), .. })
  }
  let result = @bridge.calculate(
    (
      #|{"kind":"frequency","dt":1,"factors":[1],"samples":[1,null],"timestamps":["0","1"],"step":"1"}
    ),
  )
  assert_true(
    @json.parse(result[:]) is { "row": 2, "error": "invalid sample", .. },
  )
}
