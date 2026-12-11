///|
// Generated with Bao 0.13.1 from the UTF-8 text without a final newline.
let single_slice = b"\x1c\x00\x00\x00\x00\x00\x00\x00MoonBit verifies Bao slices."

///|
let single_hash = "180154ee0644dede1b4f11d1a4e373fb5525b950699a709f1a25918723ef65fc"

///|
let empty_hash = "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"

///|
fn root_of(hash : String) -> @moonbao.RootHash raise {
  guard @moonbao.RootHash::from_hex(hash) is Ok(root) else {
    fail("invalid test root hash")
  }
  root
}

///|
fn range_of(offset : UInt64, count : UInt64) -> @moonbao.ByteRange raise {
  guard @moonbao.ByteRange::new(offset, count) is Ok(range) else {
    fail("invalid test byte range")
  }
  range
}

///|
test "extract a byte range from a reference Bao slice" {
  let verified = @moonbao.decode_slice(
    root_of(single_hash),
    range_of(8UL, 8UL),
    single_slice[:],
  )
  guard verified is Ok(slice) else { fail("valid slice was rejected") }
  assert_eq(slice.offset, 8UL)
  assert_eq(slice.data, b"verifies")
  assert_eq(slice.verified_file_length, Some(28UL))
}

///|
test "empty content still needs the correct root hash" {
  let empty = b"\x00\x00\x00\x00\x00\x00\x00\x00"
  let range = range_of(0UL, 0UL)
  guard @moonbao.decode_slice(root_of(empty_hash), range, empty[:]) is Ok(slice) else {
    fail("valid empty slice was rejected")
  }
  assert_eq(slice.data, b"")
  assert_eq(slice.verified_file_length, Some(0UL))
  assert_true(
    @moonbao.decode_slice(root_of(single_hash), range, empty[:])
    is Err(HashMismatch),
  )
}

///|
test "bad root and changed data are rejected without returning bytes" {
  let range = range_of(8UL, 8UL)
  assert_true(
    @moonbao.decode_slice(root_of(empty_hash), range, single_slice[:])
    is Err(HashMismatch),
  )
  let changed = single_slice[:35].to_owned() + b"!"
  assert_true(
    @moonbao.decode_slice(root_of(single_hash), range, changed[:])
    is Err(HashMismatch),
  )
  assert_true(
    @moonbao.decode_slice(root_of(single_hash), range, single_slice[:35])
    is Err(Truncated),
  )
}
