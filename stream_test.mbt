///|
test "stream emits authenticated bytes and propagates source errors" {
  let root = root_of(single_hash)
  let range = range_of(8UL, 8UL)
  let mut cursor = 0
  let read : (Int32) -> Result[Bytes, @moonbao.BaoError] = size => {
    let end = cursor + size
    if end > single_slice.length() {
      return Err(Truncated)
    }
    let bytes = single_slice[cursor:end].to_owned()
    cursor = end
    Ok(bytes)
  }
  let emitted : Array[Bytes] = []
  let outcome = @moonbao.verify_slice_stream(root, range, read, part => {
    emitted.push(part.to_owned())
    Ok(())
  })
  assert_true(outcome is Err(Truncated))
  assert_eq(emitted, [b"verifies"])
}
