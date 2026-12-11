///|
test "header is an unsigned little-endian length" {
  assert_eq(
    @format.read_length(b"\x01\x02\x03\x04\x05\x06\x07\x88"[:]),
    Some(0x8807060504030201UL),
  )
}

///|
test "all short headers are truncated" {
  let bytes = b"\x00\x00\x00\x00\x00\x00\x00"
  for length in 0..<=7 {
    assert_eq(@format.read_length(bytes[:length]), None)
  }
}
