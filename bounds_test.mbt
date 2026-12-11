///|
fn final_chunk_slice() -> Bytes {
  three_chunk_header + three_chunk_root_proof + input_bytes(2048, 1)
}

///|
test "an authenticated final chunk bounds large and empty requests" {
  let encoded = final_chunk_slice()
  let root = root_of(three_chunk_hash)
  for
    (offset, count, expected) in [
      (2048UL, 9999UL, input_bytes(2048, 1)),
      (2048UL, 0UL, b""),
      (2049UL, 8UL, b""),
      (18446744073709551615UL, 0UL, b""),
    ] {
    guard @moonbao.decode_slice(root, range_of(offset, count), encoded[:])
      is Ok(slice) else {
      fail("expected authenticated EOF")
    }
    assert_eq(slice.data, expected)
    assert_eq(slice.verified_file_length, Some(2049UL))
  }
}

///|
test "a rewritten header cannot expose an unverified file length" {
  let forged_header = b"\x02\x08\x00\x00\x00\x00\x00\x00"
  let partial = forged_header +
    three_chunk_root_proof +
    three_chunk_left_proof +
    input_bytes(0, 1024)
  let root = root_of(three_chunk_hash)
  guard @moonbao.decode_slice(root, range_of(3UL, 4UL), partial[:]) is Ok(slice) else {
    fail("expected authentic bytes from the first chunk")
  }
  assert_eq(slice.data, input_bytes(3, 4))
  assert_eq(slice.verified_file_length, None)
  let fake_tail = forged_header + three_chunk_root_proof + input_bytes(2048, 2)
  assert_true(
    @moonbao.decode_slice(root, range_of(2050UL, 0UL), fake_tail[:])
    is Err(HashMismatch),
  )
}

///|
test "limits apply to input and the authenticated output independently" {
  let root = root_of(single_hash)
  let range = range_of(8UL, 8UL)
  let exact = @moonbao.DecodeLimits::new(
    max_input_bytes=36UL,
    max_output_bytes=8UL,
  )
  assert_true(
    @moonbao.decode_slice(root, range, single_slice[:], limits=exact) is Ok(_),
  )
  let tiny_input = @moonbao.DecodeLimits::new(
    max_input_bytes=35UL,
    max_output_bytes=8UL,
  )
  assert_true(
    @moonbao.decode_slice(root, range, single_slice[:], limits=tiny_input)
    is Err(InputLimitExceeded),
  )
  let tiny_output = @moonbao.DecodeLimits::new(
    max_input_bytes=36UL,
    max_output_bytes=7UL,
  )
  assert_true(
    @moonbao.decode_slice(root, range, single_slice[:], limits=tiny_output)
    is Err(OutputLimitExceeded),
  )
  let encoded = final_chunk_slice()
  let one_byte = @moonbao.DecodeLimits::new(
    max_input_bytes=128UL,
    max_output_bytes=1UL,
  )
  assert_true(
    @moonbao.decode_slice(
      root_of(three_chunk_hash),
      range_of(2048UL, 80000UL),
      encoded[:],
      limits=one_byte,
    )
    is Ok(_),
  )
}

///|
test "every strict prefix of a multi-node slice fails without returning data" {
  let encoded = three_chunk_header +
    three_chunk_root_proof +
    three_chunk_left_proof +
    input_bytes(1024, 1025)
  let root = root_of(three_chunk_hash)
  let range = range_of(2047UL, 2UL)
  for size in 0..<encoded.length() {
    assert_true(
      @moonbao.decode_slice(root, range, encoded[:size]) is Err(Truncated),
    )
  }
}

///|
test "trailing bytes are rejected even for a zero-byte request" {
  let encoded = final_chunk_slice() + b"extra"
  let root = root_of(three_chunk_hash)
  let range = range_of(2049UL, 0UL)
  assert_true(
    @moonbao.decode_slice(root, range, encoded[:]) is Err(TrailingData),
  )
}
