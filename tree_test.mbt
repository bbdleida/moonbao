///|
let three_chunk_hash = "5f4d72f40d7a5f82b15ca2b2e44b1de3c2ef86c426c95c1af0b6879522563030"

///|
// The first 8 and following two 64-byte records of `bao encode` 0.13.1 on
// the 2049-byte BLAKE3 fixture, whose byte i is i modulo 251.
let three_chunk_header = b"\x01\x08\x00\x00\x00\x00\x00\x00"

///|
let three_chunk_root_proof = b"\x81\x1f\x7d\x4f\x17\x35\x25\x8e\x27\xc6\x8b\x92\x14\xff\x7c\x4a\xac\x86\x6d\x47\xf7\x3d\xee\xf1\xfd\x89\x08\xb5\xe3\x8f\x80\x4f\x1a\xd5\xf7\x80\xa5\xe3\x1e\x5a\xe4\x58\x4c\x8e\xa2\x3e\x6e\x25\x6e\xda\x8d\x14\xd4\xab\xa6\x9c\x53\x50\xc4\xec\x54\xbe\x7f\x0a"

///|
let three_chunk_left_proof = b"\x5c\x9e\x65\x44\x11\xe3\x93\xd1\xf4\xbe\xc7\x10\xcc\xd5\xbc\x56\x69\xab\x17\x7d\x61\x0a\x0e\xb6\x91\xfc\xfe\xe9\x2f\xb4\xe8\xb1\x5b\x1f\x23\xb8\x39\x03\x68\xa2\xc1\x50\x95\x91\x03\x89\xd1\xb7\x16\xeb\x52\xa6\xdf\xd3\x4d\x0a\xa6\x6a\x22\xa2\x1b\x76\x1c\xa7"

///|
fn input_bytes(start : Int32, count : Int32) -> Bytes {
  Bytes::makei(count, i => ((i + start) % 251).to_byte())
}

///|
fn verify_three_chunk_slice(
  encoded : Bytes,
  offset : UInt64,
  count : UInt64,
) -> @moonbao.VerifiedSlice raise {
  guard @moonbao.decode_slice(
      root_of(three_chunk_hash),
      range_of(offset, count),
      encoded[:],
    )
    is Ok(slice) else {
    fail("expected a valid reference slice")
  }
  slice
}

///|
test "verify an unaligned interval across two full chunks" {
  let encoded = three_chunk_header +
    three_chunk_root_proof +
    three_chunk_left_proof +
    input_bytes(0, 2048)
  let slice = verify_three_chunk_slice(encoded, 1023UL, 3UL)
  assert_eq(slice.data, input_bytes(1023, 3))
  assert_eq(slice.verified_file_length, None)
}

///|
test "verify across subtrees and through a partial final chunk" {
  let encoded = three_chunk_header +
    three_chunk_root_proof +
    three_chunk_left_proof +
    input_bytes(1024, 1025)
  let slice = verify_three_chunk_slice(encoded, 2047UL, 2UL)
  assert_eq(slice.data, input_bytes(2047, 2))
  assert_eq(slice.verified_file_length, Some(2049UL))
}

///|
test "verify a tail-only slice without the left subtree" {
  let encoded = three_chunk_header +
    three_chunk_root_proof +
    input_bytes(2048, 1)
  let slice = verify_three_chunk_slice(encoded, 2048UL, 1UL)
  assert_eq(slice.data, input_bytes(2048, 1))
}

///|
test "reject a changed or incomplete parent proof" {
  let range = range_of(2048UL, 1UL)
  let root = root_of(three_chunk_hash)
  let encoded = three_chunk_header +
    b"\xff" +
    three_chunk_root_proof[1:].to_owned() +
    input_bytes(2048, 1)
  assert_true(
    @moonbao.decode_slice(root, range, encoded[:]) is Err(HashMismatch),
  )
  assert_true(
    @moonbao.decode_slice(root, range, encoded[:71]) is Err(Truncated),
  )
}
