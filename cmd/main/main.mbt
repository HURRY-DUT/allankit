///|
/// NIST SP 1065, Tables 29-30, one-second sampling.
fn main {
  let data = [892.0, 809.0, 823.0, 798.0, 671.0, 644.0, 883.0, 903.0, 677.0]
  let results = @allankit.analyze(data, dt=1.0, factors=[1, 2]) catch {
    e => {
      println(e)
      return
    }
  }
  println(@json.to_json(results).stringify())
}
