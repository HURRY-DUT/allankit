///|
test "fixed grid above 2^53, including a gap at a chunk boundary" {
  let start = 9007199254740993L
  let s = @allankit.TimedStream::new(dt=1.0, step=1L, factors=[1, 2])
  assert_eq(s.push(start, 0.0), 0L)
  assert_eq(s.push(start + 1L, 2.0), 0L)
  let first = s.snapshot()
  assert_eq(s.push(start + 4L, 100.0), 2L)
  assert_eq(s.push(start + 5L, 101.0), 0L)
  assert_eq(s.push(start + 6L, 102.0), 0L)
  let p = s.snapshot()
  assert_eq(first[0].oadev.unwrap().terms, 1)
  assert_eq(p[0].oadev.unwrap().terms, 3)
  assert_eq(p[0].oadev.unwrap().value, 1.0)
  assert_true(p[1].oadev is None)
}

///|
test "invalid readings leave both timeline and history intact" {
  for step in [0L, -1L] {
    assert_true(
      (Ok(@allankit.TimedStream::new(dt=1.0, step~, factors=[1])) catch {
        e => Err(e)
      })
      is Err(@allankit.InvalidStep),
    )
  }
  let s = @allankit.TimedStream::new(dt=0.2, step=10L, factors=[1])
  assert_true(
    (Ok(s.push(-1L, 3.0)) catch { e => Err(e) })
    is Err(@allankit.NegativeTimestamp),
  )
  assert_eq(s.push(7L, 1.0), 0L)
  assert_true(
    (Ok(s.push(7L, 3.0)) catch { e => Err(e) })
    is Err(@allankit.DuplicateTimestamp),
  )
  assert_true(
    (Ok(s.push(6L, 3.0)) catch { e => Err(e) })
    is Err(@allankit.ReversedTimestamp),
  )
  assert_true(
    (Ok(s.push(28L, 3.0)) catch { e => Err(e) }) is Err(@allankit.OffGrid),
  )
  assert_true(
    (Ok(s.push(37L, @double.infinity)) catch { e => Err(e) })
    is Err(@allankit.AnalysisFailure(@allankit.InvalidSample)),
  )
  assert_eq(s.push(17L, 3.0), 0L)
  assert_true(
    s.snapshot() == @allankit.analyze([1.0, 3.0], dt=0.2, factors=[1]),
  )
}

///|
test "a phase break resets the baseline and does not bridge a lock loss" {
  let s = @allankit.TimedStream::new(
    dt=1.0,
    step=10L,
    factors=[1, 2],
    input=Phase,
  )
  let times = [0L, 10L, 20L, 40L, 50L, 60L]
  for i, v in [0.0, 1.0, 4.0, 100.0, 102.0, 106.0] {
    assert_eq(s.push(times[i], v), if i == 3 { 1L } else { 0L })
  }
  let p = s.snapshot()
  assert_eq(p[0].oadev.unwrap().terms, 2)
  assert_true((p[0].oadev.unwrap().value - 2.0.sqrt()).abs() < 1.0e-14)
  assert_true(p[1].oadev is None)
}

///|
test "Int64 maximum gap costs one reset, without padding the stream" {
  let s = @allankit.TimedStream::new(dt=1.0, step=1L, factors=[1])
  assert_eq(s.push(0L, 1.0), 0L)
  assert_eq(s.push(9223372036854775807L, 2.0), 9223372036854775806L)
  assert_true(s.snapshot()[0].oadev is None)
}

///|
test "all six statistics agree with explicit breaks at nonzero origins" {
  for input in [@allankit.Frequency, @allankit.Phase] {
    let timed = @allankit.TimedStream::new(
      dt=0.25,
      step=3L,
      factors=[5, 1, 2, 3],
      input~,
    )
    let manual = @allankit.Stream::new(dt=0.25, factors=[5, 1, 2, 3], input~)
    let mut t = 7L
    for i in 0..<97 {
      let value = ((i * i + 7 * i) % 23).to_double()
      let gap = i == 11 || i == 14 || i == 15 || i == 80
      if gap {
        manual.gap()
        t += 6L
      }
      manual.push(value)
      assert_eq(timed.push(t, value), if gap { 2L } else { 0L })
      t += 3L
    }
    assert_true(timed.snapshot() == manual.snapshot())
  }
}
