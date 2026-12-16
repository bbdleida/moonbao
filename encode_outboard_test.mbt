///|
test "outboard encoding matches the Bao CLI fixture" {
  let data = input_bytes(0, 2049)
  let (root, proof) = @moonbao.encode_outboard(data[:])
  assert_eq(root.bytes(), root_of(three_chunk_hash).bytes())
  assert_eq(
    proof,
    three_chunk_header + three_chunk_root_proof + three_chunk_left_proof,
  )
}
