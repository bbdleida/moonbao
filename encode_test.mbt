///|
test "combined encoding matches the Bao CLI fixture" {
  let data = input_bytes(0, 2049)
  let (root, encoded) = @moonbao.encode_combined(data[:])
  assert_eq(root.bytes(), root_of(three_chunk_hash).bytes())
  assert_eq(
    encoded,
    three_chunk_header + three_chunk_root_proof + three_chunk_left_proof + data,
  )
}
