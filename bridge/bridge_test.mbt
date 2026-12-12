///|
test "flat numeric input, explicit gaps and nullable estimates" {
  let reply = @bridge.calculate(
    (
      #|{"kind":"frequency","dt":1,"factors":[1],"samples":[2,2,null,6,6]}
    ),
  )
  let row = @json.parse(reply[:])
  assert_true(
    row
    is {
      "rows": [
        { "m": 1, "adev": { "terms": 2, "value": 0, .. }, "hdev": Null, .. },
      ],
      ..
    },
  )
}

///|
test "reject malformed requests without returning partial results" {
  for
    input in [
      "{",
      (
        #|{"kind":"pressure","dt":1,"factors":[1],"samples":[0]}
      ),
      (
        #|{"kind":"phase","dt":1,"factors":[1],"samples":[0,"1",2]}
      ),
      (
        #|{"kind":"frequency","dt":1,"factors":[0],"samples":[1,2]}
      ),
    ] {
    let text = @bridge.calculate(input)
    assert_true(@json.parse(text[:]) is { "error": String(_), .. })
  }
}
