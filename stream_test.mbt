///|
test "pooled terms: three unequal runs, no shared endpoints" {
  let s = @allankit.Stream::new(dt=0.125, factors=[2])
  s.push_many([0.0, 0.0, 0.0])
  s.gap()
  s.push_many([99.0, 100.0, 101.0, 102.0, 103.0, 104.0, 105.0, 106.0, 107.0])
  s.gap()
  s.gap()
  s.push_many([2.0, 4.0, 1.0, 1.0, 1.0, 1.0])
  check_point(
    s.snapshot()[0],
    [
      1.2649110640673518, 1.2963624321753373, 1.299038105676658, 0.1875, 0.47140452079103173,
      0.3651483716701107,
    ],
    Array::make(6, 1.0e-13),
    [5, 9, 7, 7, 3, 5],
  )
}

///|
test "phase reacquisition must not introduce frequency across a loss of lock" {
  let s = @allankit.Stream::new(dt=0.5, factors=[1, 2], input=Phase)
  s.push_many([100.0, 100.5, 101.5, 103.0])
  s.gap()
  s.push_many([-10.0, -9.5, -8.5, -7.0])
  check_point(
    s.snapshot()[0],
    [
      0.707106781186548, 0.707106781186548, 0.707106781186548, 0.204124145231932,
      0.0, 0.0,
    ],
    Array::make(6, 1.0e-14),
    [4, 4, 4, 4, 2, 2],
  )
  assert_true(s.snapshot()[1].oadev is None)
}

///|
test "chunks and repeated snapshots agree with batch and accumulated phase" {
  let y = [4.0, 1.0, -5.0, 2.0, -6.0, 7.0, 2.0, 4.0, -2.0, 9.0]
  let x = [100.0]
  let mut last = 100.0
  for value in y {
    last += 0.25 * value
    x.push(last)
  }
  let factors = [3, 1, 2, 5, 6]
  let expected = @allankit.analyze(y, dt=0.25, factors~)
  assert_eq(expected[0].tau, 0.75)
  assert_true(expected == @allankit.analyze(x, dt=0.25, factors~, input=Phase))
  let s = @allankit.Stream::new(dt=0.25, factors~)
  s.push_many([4.0, 1.0, -5.0])
  let old = s.snapshot()
  s.push_many([])
  s.push_many([2.0, -6.0, 7.0, 2.0, 4.0, -2.0, 9.0])
  assert_true(s.snapshot() == expected)
  assert_true(s.snapshot() == expected)
  assert_true(old[0].adev is None)
}

///|
test "linear ramp has vanishing Hadamard deviation" {
  let series = Array::makei(31, i => 1.0e12 + i.to_double() * 0.125)
  for p in @allankit.analyze(series, dt=0.2, factors=[1, 2, 3, 5, 8]) {
    let want = p.m.to_double() * 0.125 / 2.0.sqrt()
    assert_true((p.oadev.unwrap().value - want).abs() < 1.0e-14)
    assert_true(p.ohdev.unwrap().value == 0.0)
    assert_true(p.hdev.unwrap().value == 0.0)
  }
}

///|
test "zero deviation is distinct from insufficient data and giant factors are lazy" {
  let s = @allankit.Stream::new(dt=1.0, factors=[2, 2147483647])
  assert_true(s.snapshot()[0].oadev is None)
  s.push_many([3.0, 3.0, 3.0, 3.0])
  let p = s.snapshot()[0]
  assert_true(p.adev.unwrap().value == 0.0)
  assert_eq(p.oadev.unwrap().terms, 1)
  assert_true(p.mdev is None && p.hdev is None)
  s.push(3.0)
  assert_eq(s.snapshot()[0].mdev.unwrap().terms, 1)
  assert_true(s.snapshot()[0].ohdev is None)
  s.push(3.0)
  assert_eq(s.snapshot()[0].hdev.unwrap().terms, 1)
  assert_true(s.snapshot()[1].oadev is None)
}

///|
test "scaled RMS survives tiny and large finite differences" {
  for step in [1.0e-220, 1.0e200] {
    let p = @allankit.analyze([0.0, step, 0.0], dt=1.0, factors=[1])[0]
    assert_true(
      (p.oadev.unwrap().value / step - 1.0 / 2.0.sqrt()).abs() < 1.0e-14,
    )
  }
}

///|
test "configuration rejects non-positive, duplicate or unrepresentable factors" {
  for dt in [0.0, -1.0, @double.not_a_number, @double.infinity] {
    let value = Ok(@allankit.Stream::new(dt~, factors=[1])) catch {
      e => Err(e)
    }
    assert_true(value is Err(@allankit.InvalidInterval))
  }
  assert_true(
    (Ok(@allankit.Stream::new(dt=1.0, factors=[])) catch { e => Err(e) })
    is Err(@allankit.MissingFactors),
  )
  assert_true(
    (Ok(@allankit.Stream::new(dt=1.0, factors=[0])) catch { e => Err(e) })
    is Err(@allankit.InvalidFactor(0)),
  )
  assert_true(
    (Ok(@allankit.Stream::new(dt=1.0, factors=[4, 1, 4])) catch { e => Err(e) })
    is Err(@allankit.RepeatedFactor(4)),
  )
  assert_true(
    (Ok(@allankit.Stream::new(dt=1.0e308, factors=[2])) catch { e => Err(e) })
    is Err(@allankit.InvalidFactor(2)),
  )
}

///|
test "invalid sample rejected without state change, numeric limit invalidates stream" {
  let s = @allankit.Stream::new(dt=1.0, factors=[1, 2])
  s.push(1.0)
  assert_true(
    (Ok(s.push(@double.not_a_number)) catch { e => Err(e) })
    is Err(@allankit.InvalidSample),
  )
  s.push(1.0)
  assert_true(s.snapshot()[0].oadev.unwrap().value == 0.0)
  s.push(1.0e308)
  assert_true(
    (Ok(s.push(-1.0e308)) catch { e => Err(e) }) is Err(@allankit.NumericLimit),
  )
  assert_true(
    (Ok(s.snapshot()) catch { e => Err(e) }) is Err(@allankit.NumericLimit),
  )
  let tiny = @allankit.Stream::new(dt=1.0e308, factors=[1], input=Phase)
  tiny.push(0.0)
  assert_true(
    (Ok(tiny.push(1.0e-20)) catch { e => Err(e) })
    is Err(@allankit.NumericLimit),
  )
}
