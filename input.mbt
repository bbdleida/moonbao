///|
/// A 32-byte BLAKE3 root hash. The caller supplies its trusted value.
pub struct RootHash {
  priv digest : Bytes
}

///|
/// A half-open byte range `[offset, offset + count)`.
pub struct ByteRange {
  offset : UInt64
  count : UInt64
}

///|
/// Input errors for a Bao slice request.
#derive(Eq, Debug)
pub(all) enum BaoError {
  InvalidRootHash
  RangeOverflow
  Truncated
  HashMismatch
  InputLimitExceeded
  OutputLimitExceeded
  TrailingData
}

///|
fn hex_nibble(digit : UInt16) -> Byte? {
  let code = digit.to_int()
  if code >= 48 && code <= 57 {
    Some((code - 48).to_byte())
  } else if code >= 65 && code <= 70 {
    Some((code - 55).to_byte())
  } else if code >= 97 && code <= 102 {
    Some((code - 87).to_byte())
  } else {
    None
  }
}

///|
/// Parses a 64-character hexadecimal representation of a BLAKE3 root hash.
pub fn RootHash::from_hex(hex : String) -> Result[RootHash, BaoError] {
  if hex.length() != 64 {
    return Err(InvalidRootHash)
  }
  let digest = Array::make(32, b'\x00')
  for i in 0..<32 {
    guard hex_nibble(hex[i * 2]) is Some(high) &&
      hex_nibble(hex[i * 2 + 1]) is Some(low) else {
      return Err(InvalidRootHash)
    }
    digest[i] = (high << 4) | low
  }
  Ok({ digest: Bytes::from_array(digest[:]), })
}

///|
/// Creates a byte range if its exclusive end fits in an unsigned 64-bit value.
pub fn ByteRange::new(
  offset : UInt64,
  count : UInt64,
) -> Result[ByteRange, BaoError] {
  if offset + count < offset {
    Err(RangeOverflow)
  } else {
    Ok({ offset, count, })
  }
}

///|
/// Returns the immutable 32-byte digest.
pub fn RootHash::bytes(self : RootHash) -> Bytes {
  self.digest
}
