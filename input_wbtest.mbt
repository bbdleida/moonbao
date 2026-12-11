///|
test "root hash accepts upper and lower case hexadecimal" {
  guard RootHash::from_hex(
      "0123456789aBcDeF0123456789aBcDeF0123456789aBcDeF0123456789aBcDeF",
    )
    is Ok(root) else {
    fail("expected a root hash")
  }
  assert_eq(root.digest[0], b'\x01')
  assert_eq(root.digest[31], b'\xef')
}

///|
test "root hash rejects bad lengths and characters" {
  assert_true(RootHash::from_hex("ab") is Err(InvalidRootHash))
  assert_true(
    RootHash::from_hex(
      "0123456789aBcDeF0123456789aBcDeF0123456789aBcDeF0123456789aBcDeG",
    )
    is Err(InvalidRootHash),
  )
}

///|
test "byte range checks its exclusive end" {
  let max : UInt64 = 18446744073709551615UL
  guard ByteRange::new(max - 1, 1) is Ok(range) else {
    fail("expected a valid final range")
  }
  assert_eq(range.offset, max - 1)
  assert_eq(range.count, 1)
  assert_true(ByteRange::new(max, 0) is Ok(_))
  assert_true(ByteRange::new(max, 1) is Err(RangeOverflow))
}
