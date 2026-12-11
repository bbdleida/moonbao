///|
/// The requested bytes and, when the final chunk is verified, the file length.
pub struct VerifiedSlice {
  offset : UInt64
  data : Bytes
  verified_file_length : UInt64?
}

///|
/// Verifies a Bao slice with the supplied trusted root hash.
pub fn decode_slice(
  root : RootHash,
  range : ByteRange,
  encoded : BytesView,
) -> Result[VerifiedSlice, BaoError] {
  guard @format.read_length(encoded) is Some(length) else {
    return Err(Truncated)
  }
  if length > 1024UL {
    return Err(UnsupportedTree)
  }
  let end = 8 + length.to_int()
  if encoded.length() < end {
    return Err(Truncated)
  }
  let chunk = encoded[8:end]
  if @blake3.chunk_hash(chunk, 0UL, root=true) != root.bytes() {
    return Err(HashMismatch)
  }
  let start = @cmp.minimum(range.offset, length).to_int()
  let stop = @cmp.minimum(range.offset + range.count, length).to_int()
  Ok({
    offset: range.offset,
    data: chunk[start:stop].to_owned(),
    verified_file_length: Some(length),
  })
}
