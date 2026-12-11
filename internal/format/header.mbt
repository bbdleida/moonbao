///|
/// Reads the claimed content length. A caller must authenticate it before exposing it.
pub fn read_length(encoded : BytesView) -> UInt64? {
  if encoded.length() < 8 {
    return None
  }
  let mut length = 0UL
  for i in 0..<8 {
    length = length | (encoded[i].to_uint64() << (i * 8))
  }
  Some(length)
}
