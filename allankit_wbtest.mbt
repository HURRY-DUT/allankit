///|
test "rolling sum retains a small residual after cancellation and rotates" {
  let w = Rolling::new(3)
  assert_true(w.feed(1.0e20) is None)
  assert_true(w.feed(1.0) is None)
  assert_true(w.feed(-1.0e20) == Some(1.0 / 3.0))
  assert_true(w.feed(1.0e20) == Some(1.0 / 3.0))
  assert_true(w.feed(4.0) == Some(4.0 / 3.0))
  assert_true(w.feed(-1.0e20) == Some(4.0 / 3.0))
}
