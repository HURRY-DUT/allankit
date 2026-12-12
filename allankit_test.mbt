///|
/// Published values are rounded to six or seven significant digits.
/// Tolerance is an absolute half unit in the last displayed decimal place.
fn check_point(
  point : @allankit.Point,
  want : Array[Double],
  errors : Array[Double],
  counts : Array[Int32],
) -> Unit raise {
  let metrics = [
    point.adev,
    point.oadev,
    point.mdev,
    point.tdev,
    point.hdev,
    point.ohdev,
  ]
  for i, estimate in metrics {
    guard estimate is Some(e) else { fail("missing estimate") }
    assert_eq(e.terms, counts[i])
    assert_true((e.value - want[i]).abs() <= errors[i])
  }
}

///|
/// W. J. Riley, NIST SP 1065 (2008), Tables 29 and 30, p. 107.
test "nine frequency samples: all six deviations at m = 1 and 2" {
  let data = [892.0, 809.0, 823.0, 798.0, 671.0, 644.0, 883.0, 903.0, 677.0]
  let p = @allankit.analyze(data, dt=1.0, factors=[1, 2])
  check_point(
    p[0],
    [91.22945, 91.22945, 91.22945, 52.67135, 70.80607, 70.80607],
    Array::make(6, 5.0e-6),
    [8, 8, 8, 8, 7, 7],
  )
  check_point(
    p[1],
    [115.8082, 85.95287, 74.78849, 86.35831, 116.7980, 85.61487],
    [5.0e-5, 5.0e-6, 5.0e-6, 5.0e-6, 5.0e-5, 5.0e-6],
    [3, 6, 5, 5, 2, 4],
  )
}

///|
/// Include the seed as sample zero. NIST SP 1065 eq. (73), Tables 31-32.
test "Park-Miller 1000-point fixture: m=1,10,100" {
  let mut seed = 1234567890L
  let y = Array::makei(1000, _ => {
    let result = seed.to_double() / 2147483647.0
    seed = seed * 16807L % 2147483647L
    result
  })
  let p = @allankit.analyze(y, dt=1.0, factors=[1, 10, 100])
  check_point(
    p[0],
    [0.2922319, 0.2922319, 0.2922319, 0.1687202, 0.2943883, 0.2943883],
    Array::make(6, 5.0e-8),
    [999, 999, 999, 999, 998, 998],
  )
  check_point(
    p[1],
    [0.09965736, 0.09159953, 0.06172376, 0.3563623, 0.1052754, 0.09581083],
    [5.0e-9, 5.0e-9, 5.0e-9, 5.0e-8, 5.0e-8, 5.0e-9],
    [99, 981, 972, 972, 98, 971],
  )
  check_point(
    p[2],
    [0.03897804, 0.03241343, 0.02170921, 1.253382, 0.03910861, 0.03237638],
    [5.0e-9, 5.0e-9, 5.0e-9, 5.0e-7, 5.0e-9, 5.0e-9],
    [9, 801, 702, 702, 8, 701],
  )
}
