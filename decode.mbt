///|
/// Hard byte limits for one in-memory slice and its verified output.
pub struct DecodeLimits {
  max_input_bytes : UInt64
  max_output_bytes : UInt64
}

///|
pub fn DecodeLimits::new(
  max_input_bytes~ : UInt64,
  max_output_bytes~ : UInt64,
) -> DecodeLimits {
  { max_input_bytes, max_output_bytes, }
}

///|
/// Allows 16 MiB of encoded input and 8 MiB of verified output.
pub fn DecodeLimits::default() -> DecodeLimits {
  {
    max_input_bytes: 16UL * 1024UL * 1024UL,
    max_output_bytes: 8UL * 1024UL * 1024UL,
  }
}

///|
/// The requested bytes and, when the final chunk is verified, the file length.
pub struct VerifiedSlice {
  offset : UInt64
  data : Bytes
  verified_file_length : UInt64?
}

///|
priv struct SliceVerifier {
  encoded : BytesView
  content_length : UInt64
  first_chunk : UInt64
  last_chunk : UInt64
  range : ByteRange
  max_output_bytes : UInt64
  output : @buffer.Buffer
  mut position : Int32
}

///|
fn SliceVerifier::take(self : SliceVerifier, size : Int32) -> BytesView? {
  let start = self.position
  if size > self.encoded.length() - start {
    return None
  }
  self.position = start + size
  Some(self.encoded[start:self.position])
}

///|
fn SliceVerifier::verify_chunk(
  self : SliceVerifier,
  index : UInt64,
  expected : BytesView,
  root~ : Bool,
) -> Result[Unit, BaoError] {
  let start = index * @format.CHUNK_SIZE
  let size = @cmp.minimum(@format.CHUNK_SIZE, self.content_length - start)
  guard self.take(size.to_int()) is Some(chunk) else { return Err(Truncated) }
  let actual = @blake3.chunk_hash(chunk, index, root~)
  if actual[:] != expected {
    return Err(HashMismatch)
  }
  let take_from = @cmp.maximum(start, self.range.offset)
  let take_to = @cmp.minimum(start + size, self.range.offset + self.range.count)
  if take_from < take_to {
    if self.output.length().to_uint64() + (take_to - take_from) >
      self.max_output_bytes {
      return Err(OutputLimitExceeded)
    }
    self.output.write_bytesview(
      chunk[(take_from - start).to_int():(take_to - start).to_int()],
    )
  }
  Ok(())
}

///|
fn SliceVerifier::verify_node(
  self : SliceVerifier,
  index : UInt64,
  chunks : UInt64,
  expected : BytesView,
  root~ : Bool,
) -> Result[Unit, BaoError] {
  if chunks == 1UL {
    return self.verify_chunk(index, expected, root~)
  }
  guard self.take(64) is Some(children) else { return Err(Truncated) }
  let actual = @blake3.parent_hash(children, root~)
  if actual[:] != expected {
    return Err(HashMismatch)
  }
  let left = @format.left_count(chunks)
  let right_index = index + left
  // Bao slices omit entire subtrees outside the selected chunk interval.
  if self.first_chunk < right_index {
    if self.verify_node(index, left, children[:32], root=false) is Err(error) {
      return Err(error)
    }
  }
  if self.last_chunk >= right_index {
    return self.verify_node(
      right_index,
      chunks - left,
      children[32:],
      root=false,
    )
  }
  Ok(())
}

///|
/// Verifies a Bao slice with the supplied trusted root hash.
pub fn decode_slice(
  root : RootHash,
  range : ByteRange,
  encoded : BytesView,
  limits~ : DecodeLimits = DecodeLimits::default(),
) -> Result[VerifiedSlice, BaoError] {
  if encoded.length().to_uint64() > limits.max_input_bytes {
    return Err(InputLimitExceeded)
  }
  guard @format.read_length(encoded) is Some(length) else {
    return Err(Truncated)
  }
  let chunks = @format.chunk_count(length)
  let final_chunk = chunks - 1UL
  let end_byte = if range.count == 0UL {
    range.offset
  } else {
    range.offset + range.count - 1UL
  }
  let last_chunk = @cmp.minimum(end_byte / @format.CHUNK_SIZE, final_chunk)
  let verifier : SliceVerifier = {
    encoded,
    content_length: length,
    first_chunk: @cmp.minimum(range.offset / @format.CHUNK_SIZE, final_chunk),
    last_chunk,
    range,
    max_output_bytes: limits.max_output_bytes,
    output: @buffer.Buffer(),
    position: 8,
  }
  let digest = root.bytes()
  if verifier.verify_node(0UL, chunks, digest[:], root=true) is Err(error) {
    return Err(error)
  }
  if verifier.position != encoded.length() {
    return Err(TrailingData)
  }
  Ok({
    offset: range.offset,
    data: verifier.output.to_bytes(),
    verified_file_length: if last_chunk == final_chunk {
      Some(length)
    } else {
      None
    },
  })
}
