///|
test "verify the complete combined sample" {
  let mut offset = 0
  let read = size => {
    let end = if offset + size < single_slice.length() {
      offset + size
    } else {
      single_slice.length()
    }
    let bytes = single_slice[offset:end].to_owned()
    offset = end
    Ok(bytes)
  }
  let output : Array[Bytes] = []
  assert_true(
    @moonbao.verify_combined(root_of(single_hash), read, chunk => {
      output.push(chunk.to_owned())
      Ok(())
    })
    is Ok(28UL),
  )
  assert_eq(output, [b"MoonBit verifies Bao slices."])
}
