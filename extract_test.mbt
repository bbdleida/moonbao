///|
async test "extract a tail from combined data without reading the unrelated subtree" {
  let data = input_bytes(0, 2049)
  let (root, combined) = @moonbao.encode_combined(data[:])
  let range = range_of(2048UL, 1UL)
  let result = @moonbao.extract_slice(range, (position, size) => {
    let offset = position.to_int()
    Ok(combined[offset:offset + size].to_owned())
  })
  guard result is Ok(slice) else { fail("could not extract tail") }
  assert_eq(slice.bytes_read, 73UL)
  assert_eq(slice.read_count, 3UL)
  let decoded = @moonbao.decode_slice(root, range, slice.proof[:])
  guard decoded is Ok(decoded) else { fail("could not verify tail") }
  assert_eq(decoded.data, data[2048:].to_owned())
}
